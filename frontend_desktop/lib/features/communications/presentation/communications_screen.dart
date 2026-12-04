import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:record/record.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/auth_state.dart';
import '../data/local_communications_service.dart';

class CommunicationsScreen extends StatefulWidget {
  const CommunicationsScreen({super.key});

  @override
  State<CommunicationsScreen> createState() => _CommunicationsScreenState();
}

class _CommunicationsScreenState extends State<CommunicationsScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _service = LocalCommunicationsService.instance;
  final _hostController = TextEditingController();
  final _codeController = TextEditingController();
  final _messageController = TextEditingController();
  final _messageFocus = FocusNode();
  final _recorder = AudioRecorder();
  final _audioPlayer = AudioPlayer();
  final _threadScrollController = ScrollController();
  late final StreamSubscription<void> _audioCompleteSubscription;
  Timer? _recordingTimer;
  Future<void>? _initialization;
  String? _selectedConversationId;
  String? _visibleThreadId;
  String? _lastScrolledConversationId;
  String? _lastScrolledMessageId;
  String? _playingVoiceMessageId;
  String? _recordingPath;
  String? _recordingConversationId;
  DateTime? _recordingStartedAt;
  ChatReference? _selectedReference;
  ChatReference? _openedReference;
  int _recordingElapsedSeconds = 0;
  bool _recording = false;
  bool _working = false;
  String? _pageError;

  int get _userId => AuthState().currentUser!.id;

  @override
  void initState() {
    super.initState();
    _audioCompleteSubscription = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingVoiceMessageId = null);
    });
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
      await _service.startAutomaticConnection();
      if (_service.isConnected) await _service.sync();
    } on Object catch (error) {
      _pageError = 'Impossible d’ouvrir la messagerie locale : $error';
    }
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    unawaited(_audioCompleteSubscription.cancel());
    if (_recording) unawaited(_recorder.cancel());
    unawaited(_recorder.dispose());
    unawaited(_audioPlayer.dispose());
    _threadScrollController.dispose();
    _hostController.dispose();
    _codeController.dispose();
    _messageController.dispose();
    _messageFocus.dispose();
    super.dispose();
  }

  Future<void> _startRelay() async {
    await _runAction(() async => _service.startRelay());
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
    setState(() {
      _selectedConversationId = conversation.id;
      _openedReference = null;
    });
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
        reference: _selectedReference,
      );
      if (mounted) setState(() => _selectedReference = null);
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

  Future<void> _chooseReference() async {
    final reference = await showDialog<ChatReference>(
      context: context,
      builder: (context) => const _ChatReferenceDialog(),
    );
    if (reference != null && mounted) {
      setState(() => _selectedReference = reference);
    }
  }

  Future<void> _startVoiceRecording() async {
    if (!Platform.isWindows) {
      setState(
        () => _pageError =
            'Les messages vocaux sont disponibles sur le poste Windows.',
      );
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        setState(
          () => _pageError =
              'Autorisez l’accès au microphone dans les paramètres Windows.',
        );
        return;
      }
      final conversationId = _selectedConversationId;
      if (conversationId == null) return;
      final path = _service.newVoiceRecordingPath();
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 24000,
          numChannels: 1,
        ),
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _recordingPath = path;
        _recordingConversationId = conversationId;
        _recordingStartedAt = DateTime.now();
        _recordingElapsedSeconds = 0;
        _recording = true;
        _pageError = null;
      });
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        final startedAt = _recordingStartedAt;
        if (startedAt == null || !mounted) return;
        final elapsed = DateTime.now().difference(startedAt).inSeconds;
        setState(() => _recordingElapsedSeconds = elapsed);
        if (elapsed >=
            LocalCommunicationsService.maxVoiceMessageDurationMs ~/ 1000) {
          unawaited(_stopVoiceRecording());
        }
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _pageError = 'Microphone indisponible : $error');
      }
    }
  }

  Future<void> _stopVoiceRecording() async {
    if (!_recording) return;
    _recordingTimer?.cancel();
    _recordingTimer = null;
    try {
      final path = await _recorder.stop() ?? _recordingPath;
      final startedAt = _recordingStartedAt;
      final conversationId = _recordingConversationId;
      if (!mounted) return;
      setState(() {
        _recording = false;
        _recordingPath = null;
        _recordingConversationId = null;
        _recordingStartedAt = null;
      });
      if (path == null || startedAt == null || conversationId == null) return;
      await _runAction(() async {
        final message = await _service.sendVoiceMessage(
          conversationId: conversationId,
          source: File(path),
          reference: _selectedReference,
          durationMs: DateTime.now()
              .difference(startedAt)
              .inMilliseconds
              .clamp(1, LocalCommunicationsService.maxVoiceMessageDurationMs)
              .toInt(),
        );
        if (mounted) setState(() => _selectedReference = null);
        if (message.pending && mounted) {
          setState(() {
            _pageError = 'Message vocal conservé sur ce poste ; il sera envoyé au retour du relais.';
          });
        }
      });
      final temporaryFile = File(path);
      if (await temporaryFile.exists()) await temporaryFile.delete();
    } on Object catch (error) {
      if (mounted) {
        setState(() => _pageError = 'Envoi vocal impossible : $error');
      }
    }
  }

  Future<void> _playVoiceMessage(ChatMessage message) async {
    try {
      if (_playingVoiceMessageId == message.id) {
        if (_audioPlayer.state == PlayerState.playing) {
          await _audioPlayer.pause();
        } else if (_audioPlayer.state == PlayerState.paused) {
          await _audioPlayer.resume();
        }
        return;
      }
      await _audioPlayer.stop();
      final file = await _service.audioFileFor(message);
      if (await file.length() == 0) {
        throw StateError('Le fichier du message vocal est vide.');
      }
      await _audioPlayer.play(DeviceFileSource(file.path));
      if (mounted) setState(() => _playingVoiceMessageId = message.id);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _playingVoiceMessageId = null;
          _pageError = 'Lecture vocale impossible : $error';
        });
      }
    }
  }

  void _showReferenceDetails(ChatReference reference) {
    setState(() => _openedReference = reference);
  }

  void _scrollToLatestIfNeeded(
    String conversationId,
    List<ChatMessage> messages,
  ) {
    _visibleThreadId = conversationId;
    final latestMessageId = messages.isEmpty ? null : messages.last.id;
    if (_lastScrolledConversationId == conversationId &&
        _lastScrolledMessageId == latestMessageId) {
      return;
    }
    _lastScrolledConversationId = conversationId;
    _lastScrolledMessageId = latestMessageId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _visibleThreadId != conversationId ||
          !_threadScrollController.hasClients) {
        return;
      }
      _threadScrollController.animateTo(
        _threadScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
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
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF4F6F8),
      endDrawer: AnimatedBuilder(
        animation: _service,
        builder: (context, _) => _buildSettingsDrawer(),
      ),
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
              'Messages et vocaux sur le réseau du bureau',
              style: TextStyle(fontSize: 11, color: Color(0xFF68778A)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Paramètres de communication',
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            icon: const Icon(Icons.settings_outlined),
          ),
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
        Container(
          width: double.infinity,
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(
            children: [
              Icon(
                _service.isConnected ? Icons.circle : Icons.circle_outlined,
                size: 12,
                color: _service.isConnected
                    ? const Color(0xFF16835D)
                    : const Color(0xFF68778A),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _service.connectionStatus ?? 'Connexion au réseau local…',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (_working)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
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
              : Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 14),
                      Text(
                        _service.connectionStatus ??
                            'Recherche des autres postes…',
                        style: const TextStyle(color: Color(0xFF68778A)),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () =>
                            unawaited(_service.startAutomaticConnection()),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Relancer la recherche'),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildSettingsDrawer() => Drawer(
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Paramètres de communication',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'La recherche et la connexion entre les postes se font automatiquement.',
            style: TextStyle(color: Color(0xFF68778A)),
          ),
          const SizedBox(height: 18),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.circle,
              size: 12,
              color: _service.isConnected
                  ? const Color(0xFF16835D)
                  : const Color(0xFF68778A),
            ),
            title: Text(_service.connectionStatus ?? 'Recherche du réseau…'),
            subtitle: Text(
              _service.isRelayHost
                  ? 'Ce poste partage les conversations.'
                  : 'Aucune adresse ni code à saisir.',
            ),
          ),
          if (_service.isRelayHost) ...[
            const Divider(),
            const Text(
              'NOUVEAUX POSTES',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_service.pendingDevices.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Aucun poste ne demande de connexion.',
                  style: TextStyle(color: Color(0xFF68778A)),
                ),
              )
            else
              ..._service.pendingDevices.map(
                (device) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.devices_outlined),
                  title: Text(device.name),
                  subtitle: Text(_chatRoleLabel(device.role)),
                  trailing: FilledButton(
                    onPressed: _working
                        ? null
                        : () => _runAction(
                            () =>
                                _service.approvePendingDevice(device.requestId),
                          ),
                    child: const Text('Autoriser'),
                  ),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _working
                  ? null
                  : () => _runAction(
                      () => _service.stopRelay(pauseAutomatic: true),
                    ),
              icon: const Icon(Icons.stop_circle_outlined),
              label: const Text('Arrêter le relais sur ce poste'),
            ),
          ],
          const Divider(height: 28),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Connexion manuelle (dépannage)'),
            children: [
              if (_service.isRelayHost) ...[
                FutureBuilder<List<String>>(
                  future: _service.localAddresses(),
                  builder: (context, snapshot) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Adresse locale de ce poste'),
                    subtitle: Text(snapshot.data?.join(' · ') ?? 'Recherche…'),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Code de dépannage'),
                  subtitle: Text(_service.pairingCode ?? ''),
                  trailing: IconButton(
                    tooltip: 'Copier le code',
                    onPressed: _service.pairingCode == null
                        ? null
                        : () => Clipboard.setData(
                            ClipboardData(text: _service.pairingCode!),
                          ),
                    icon: const Icon(Icons.copy_outlined),
                  ),
                ),
              ] else ...[
                TextField(
                  controller: _hostController,
                  decoration: const InputDecoration(
                    labelText: 'Adresse du relais',
                    hintText: '192.168.1.20',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _codeController,
                  decoration: const InputDecoration(
                    labelText: 'Code de dépannage',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _working ? null : _connect,
                  icon: const Icon(Icons.link),
                  label: const Text('Se connecter'),
                ),
                TextButton.icon(
                  onPressed: _working ? null : _startRelay,
                  icon: const Icon(Icons.router_outlined),
                  label: const Text('Démarrer le relais ici'),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  );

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
                            final counterpart = _counterpart(conversation);
                            return ListTile(
                              selected:
                                  conversation.id == _selectedConversationId,
                              selectedTileColor: const Color(0xFFEAF2FA),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFE8EEF5),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Icon(
                                      conversation.isGroup
                                          ? Icons.groups_outlined
                                          : Icons.person_outline,
                                      color: const Color(0xFF0B3C6E),
                                      size: 19,
                                    ),
                                    if (!conversation.isGroup &&
                                        counterpart?.isOnline == true)
                                      const Positioned(
                                        right: -5,
                                        bottom: -3,
                                        child: _OnlineDot(),
                                      ),
                                  ],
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
                                    : last.hasAudio
                                    ? 'Message vocal · ${_formatDuration(last.audioDurationMs)}'
                                    : last.reference != null
                                    ? '${last.reference!.type} · ${last.reference!.label}'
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

  Widget _buildReferenceDetailsPanel(ChatReference reference) => Container(
    width: 320,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(left: BorderSide(color: Color(0xFFDDE3EA))),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              const Icon(
                Icons.description_outlined,
                size: 19,
                color: Color(0xFF0B3C6E),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Détails de la référence',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Fermer les détails',
                onPressed: () => setState(() => _openedReference = null),
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                reference.type,
                style: const TextStyle(
                  color: Color(0xFF0B3C6E),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                reference.label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (reference.details.isNotEmpty) ...[
                const Divider(height: 24),
                for (final entry in reference.details.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key,
                          style: const TextStyle(
                            color: Color(0xFF68778A),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(entry.value),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildThread(ChatConversation conversation) {
    final messages =
        _service.messages
            .where((message) => message.conversationId == conversation.id)
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _scrollToLatestIfNeeded(conversation.id, messages);
    return Column(
      children: [
        Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          color: Colors.white,
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              if (!conversation.isGroup && _counterpart(conversation) != null)
                _OnlineDot(
                  color: _counterpart(conversation)!.isOnline
                      ? const Color(0xFF16835D)
                      : const Color(0xFF9AA5B1),
                ),
              if (!conversation.isGroup) const SizedBox(width: 8),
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
          child: Row(
            children: [
              Expanded(
                child: messages.isEmpty
                    ? const Center(
                        child: Text(
                          'Démarrez la conversation avec un message.',
                          style: TextStyle(color: Color(0xFF68778A)),
                        ),
                      )
                    : ListView.builder(
                        controller: _threadScrollController,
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
                                color: own
                                    ? const Color(0xFFDCEBFA)
                                    : Colors.white,
                                border: Border.all(
                                  color: const Color(0xFFDDE3EA),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!own)
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 3),
                                      child: Text(
                                        message.senderName,
                                        style: const TextStyle(
                                          color: Color(0xFF0B3C6E),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  if (message.reference != null &&
                                      !message.deleted)
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 6),
                                      child: InkWell(
                                        onTap: () => _showReferenceDetails(
                                          message.reference!,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEAF2FA),
                                            border: Border.all(
                                              color: const Color(0xFFC9D8E8),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.open_in_new,
                                                size: 13,
                                                color: Color(0xFF0B3C6E),
                                              ),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  '${message.reference!.type} · ${message.reference!.label}',
                                                  style: const TextStyle(
                                                    color: Color(0xFF0B3C6E),
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (message.deleted)
                                    const Text(
                                      'Message supprimé',
                                      style: TextStyle(
                                        color: Color(0xFF68778A),
                                        fontStyle: FontStyle.italic,
                                      ),
                                    )
                                  else if (message.hasAudio)
                                    TextButton.icon(
                                      onPressed: () =>
                                          _playVoiceMessage(message),
                                      icon: Icon(
                                        _playingVoiceMessageId == message.id &&
                                                _audioPlayer.state ==
                                                    PlayerState.playing
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                      ),
                                      label: Text(
                                        'Message vocal · ${_formatDuration(message.audioDurationMs)}',
                                      ),
                                    )
                                  else
                                    Text(
                                      message.text,
                                      style: const TextStyle(
                                        color: Color(0xFF243247),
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
                                            onPressed: () =>
                                                _deleteMessage(message),
                                            icon: const Icon(
                                              Icons.close,
                                              size: 14,
                                            ),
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
              if (_openedReference != null)
                _buildReferenceDetailsPanel(_openedReference!),
            ],
          ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_selectedReference != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2FA),
                    border: Border.all(color: const Color(0xFFC9D8E8)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.link,
                        size: 15,
                        color: Color(0xFF0B3C6E),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${_selectedReference!.type} · ${_selectedReference!.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF0B3C6E),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Retirer la référence',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 30,
                        ),
                        onPressed: () =>
                            setState(() => _selectedReference = null),
                        icon: const Icon(Icons.close, size: 16),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Ajouter une commande ou un client',
                    onPressed: _working || _recording ? null : _chooseReference,
                    icon: const Icon(Icons.add_link),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _recording
                        ? Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: const Color(0xFFCCD5DF),
                              ),
                            ),
                            child: Row(
                              children: [
                                const _OnlineDot(color: Colors.red),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Enregistrement · ${_formatDuration(_recordingElapsedSeconds * 1000)} / 05:00',
                                    style: const TextStyle(
                                      color: Colors.red,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : TextField(
                            controller: _messageController,
                            focusNode: _messageFocus,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 4000,
                            onSubmitted: (_) => _sendMessage(),
                            decoration: const InputDecoration(
                              hintText: 'Écrire un message…',
                              counterText: '',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 6),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _messageController,
                    builder: (context, value, _) {
                      if (_recording) {
                        return IconButton.filled(
                          tooltip: 'Arrêter et envoyer le message vocal',
                          onPressed: _working ? null : _stopVoiceRecording,
                          icon: const Icon(Icons.stop_rounded),
                        );
                      }

                      if (value.text.trim().isNotEmpty) {
                        return IconButton.filled(
                          tooltip: 'Envoyer',
                          onPressed: _working ? null : _sendMessage,
                          icon: const Icon(Icons.send_rounded, size: 18),
                        );
                      }
                      return IconButton.filledTonal(
                        tooltip: 'Enregistrer un message vocal',
                        onPressed: _working ? null : _startVoiceRecording,
                        icon: const Icon(Icons.mic_none),
                      );
                    },
                  ),
                ],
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

  ChatParticipant? _counterpart(ChatConversation conversation) {
    if (conversation.isGroup) return null;
    return _service.participants
        .where(
          (participant) =>
              participant.id != _userId &&
              conversation.memberIds.contains(participant.id),
        )
        .firstOrNull;
  }

  String _formatDuration(int milliseconds) {
    final seconds = milliseconds ~/ 1000;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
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
    final groupedParticipants = <String, List<ChatParticipant>>{};
    for (final participant in widget.participants) {
      groupedParticipants
          .putIfAbsent(participant.role, () => [])
          .add(participant);
    }
    final roles = groupedParticipants.keys.toList()
      ..sort((left, right) => left.compareTo(right));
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
                children: [
                  for (final role in roles) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 2),
                      child: Text(
                        _chatRoleLabel(role).toUpperCase(),
                        style: const TextStyle(
                          color: Color(0xFF68778A),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    for (final participant in groupedParticipants[role]!)
                      CheckboxListTile(
                        value: _selected.contains(participant.id),
                        secondary: _OnlineDot(
                          color: participant.isOnline
                              ? const Color(0xFF16835D)
                              : const Color(0xFF9AA5B1),
                        ),
                        title: Text(participant.name),
                        subtitle: Text(
                          participant.isOnline ? 'En ligne' : 'Hors ligne',
                        ),
                        onChanged: (selected) => setState(() {
                          if (selected == true) {
                            _selected.add(participant.id);
                          } else {
                            _selected.remove(participant.id);
                          }
                        }),
                      ),
                  ],
                ],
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

class _ChatReferenceDialog extends StatefulWidget {
  const _ChatReferenceDialog();

  @override
  State<_ChatReferenceDialog> createState() => _ChatReferenceDialogState();
}

class _ChatReferenceDialogState extends State<_ChatReferenceDialog> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  List<ChatReference> _references = const [];
  String _type = 'orders';
  String? _error;
  int _loadRequestId = 0;
  int _page = 1;
  int _lastPage = 1;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReferences();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadReferences({int page = 1}) async {
    final requestId = ++_loadRequestId;
    setState(() {
      _loading = true;
      _error = null;
      _page = page;
    });
    try {
      final uri = Uri.parse(ApiEndpoints.localCommunicationsReferences).replace(
        queryParameters: {
          'type': _type,
          'page': '$page',
          'per_page': '50',
          if (_searchController.text.trim().isNotEmpty)
            'search': _searchController.text.trim(),
        },
      );
      final response = await ApiClient().get(uri.toString());
      final references = ApiClient.extractList(
        response,
        'references',
      ).map((item) => ChatReference.fromJson(item as Map<String, dynamic>));
      final pageData = response['references'];
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _references = references.toList();
        _page = pageData is Map
            ? int.tryParse('${pageData['current_page']}') ?? page
            : page;
        _lastPage = pageData is Map
            ? int.tryParse('${pageData['last_page']}') ?? 1
            : 1;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _error = error is ApiException && error.statusCode == 404
            ? 'La route des références est absente du serveur API. Mettez le backend à jour puis réessayez.'
            : 'Chargement des références impossible : $error';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    ++_loadRequestId;
    _searchDebounce = Timer(
      const Duration(milliseconds: 300),
      () => _loadReferences(),
    );
  }

  void _changeType(String? type) {
    if (type == null || type == _type) return;
    setState(() {
      _type = type;
      _references = const [];
    });
    _loadReferences();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    child: SizedBox(
      width: 520,
      height: 560,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Ajouter une référence',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'Type de référence',
                border: OutlineInputBorder(borderRadius: BorderRadius.zero),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'orders',
                  child: Text('Commandes actives'),
                ),
                DropdownMenuItem(value: 'customers', child: Text('Clients')),
              ],
              onChanged: _changeType,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: _type == 'orders'
                    ? 'Rechercher un ticket, client ou prestation'
                    : 'Rechercher un nom, code ou téléphone',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                    TextButton(
                      onPressed: _loading ? null : () => _loadReferences(),
                      child: const Text('Réessayer'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _references.isEmpty
                  ? Center(
                      child: Text(
                        _type == 'orders'
                            ? 'Aucune commande active trouvée.'
                            : 'Aucun client actif trouvé.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.separated(
                      itemCount: _references.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final reference = _references[index];
                        final detailSummary = reference.details.entries
                            .take(3)
                            .map((entry) => '${entry.key} : ${entry.value}')
                            .join('  ·  ');
                        return Material(
                          color: Colors.white,
                          child: InkWell(
                            onTap: () => Navigator.pop(context, reference),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: const Color(0xFFDDE3EA),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    reference.label,
                                    style: const TextStyle(
                                      color: Color(0xFF0B3C6E),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (detailSummary.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      detailSummary,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF68778A),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text('Page $_page sur $_lastPage'),
                const Spacer(),
                IconButton(
                  tooltip: 'Page précédente',
                  onPressed: _loading || _page <= 1
                      ? null
                      : () => _loadReferences(page: _page - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Page suivante',
                  onPressed: _loading || _page >= _lastPage
                      ? null
                      : () => _loadReferences(page: _page + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Fermer'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _OnlineDot extends StatelessWidget {
  const _OnlineDot({this.color = const Color(0xFF16835D)});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 9,
    height: 9,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 1.5),
    ),
  );
}

String _chatRoleLabel(String role) => switch (role) {
  'admin' => 'Administration',
  'secretary' => 'Secrétariat',
  'production' => 'Production / Atelier',
  'accounting' => 'Comptabilité',
  _ => role,
};
