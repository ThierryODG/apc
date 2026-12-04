import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatIdentity {
  const ChatIdentity({
    required this.id,
    required this.name,
    required this.role,
  });

  final int id;
  final String name;
  final String role;
}

class ChatParticipant {
  const ChatParticipant({
    required this.id,
    required this.name,
    required this.role,
  });

  final int id;
  final String name;
  final String role;

  factory ChatParticipant.fromJson(Map<String, dynamic> json) =>
      ChatParticipant(
        id: json['id'] as int,
        name: json['name'] as String,
        role: json['role'] as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role};
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.name,
    required this.isGroup,
    required this.memberIds,
    required this.createdAt,
    this.lastReadAt = const {},
  });

  final String id;
  final String name;
  final bool isGroup;
  final List<int> memberIds;
  final DateTime createdAt;
  final Map<int, DateTime> lastReadAt;

  factory ChatConversation.fromJson(Map<String, dynamic> json) =>
      ChatConversation(
        id: json['id'] as String,
        name: json['name'] as String,
        isGroup: json['is_group'] as bool,
        memberIds: (json['member_ids'] as List).cast<int>(),
        createdAt: DateTime.parse(json['created_at'] as String),
        lastReadAt: (json['last_read_at'] as Map<String, dynamic>? ?? {}).map(
          (key, value) =>
              MapEntry(int.parse(key), DateTime.parse(value as String)),
        ),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'is_group': isGroup,
    'member_ids': memberIds,
    'created_at': createdAt.toIso8601String(),
    'last_read_at': lastReadAt.map(
      (key, value) => MapEntry(key.toString(), value.toIso8601String()),
    ),
  };

  ChatConversation withReadAt(int userId, DateTime value) => ChatConversation(
    id: id,
    name: name,
    isGroup: isGroup,
    memberIds: memberIds,
    createdAt: createdAt,
    lastReadAt: {...lastReadAt, userId: value},
  );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.createdAt,
    this.deleted = false,
    this.pending = false,
  });

  final String id;
  final String conversationId;
  final int senderId;
  final String senderName;
  final String text;
  final DateTime createdAt;
  final bool deleted;
  final bool pending;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    conversationId: json['conversation_id'] as String,
    senderId: json['sender_id'] as int,
    senderName: json['sender_name'] as String,
    text: json['text'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    deleted: json['deleted'] as bool? ?? false,
    pending: json['pending'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'conversation_id': conversationId,
    'sender_id': senderId,
    'sender_name': senderName,
    'text': text,
    'created_at': createdAt.toIso8601String(),
    'deleted': deleted,
    'pending': pending,
  };

  ChatMessage copyWith({bool? deleted, bool? pending}) => ChatMessage(
    id: id,
    conversationId: conversationId,
    senderId: senderId,
    senderName: senderName,
    text: text,
    createdAt: createdAt,
    deleted: deleted ?? this.deleted,
    pending: pending ?? this.pending,
  );
}

abstract interface class ChatSecretStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _PlatformChatSecretStorage implements ChatSecretStorage {
  const _PlatformChatSecretStorage();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class LocalCommunicationsService extends ChangeNotifier {
  LocalCommunicationsService({
    ChatSecretStorage? secretStorage,
    SharedPreferences? preferences,
    Future<Directory> Function()? directoryProvider,
    this.configuredRelayPort = 45733,
  }) : _secretStorage = secretStorage ?? const _PlatformChatSecretStorage(),
       _providedPreferences = preferences,
       _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static final LocalCommunicationsService instance =
      LocalCommunicationsService();
  static const _deviceIdKey = 'apc_local_chat_device_id';
  static const _relayHostKey = 'apc_local_chat_relay_host';
  static const _relayPortKey = 'apc_local_chat_relay_port';
  static const _pairingCodeKey = 'apc_local_chat_pairing_code';
  static const _tokenPrefix = 'apc_local_chat_token_';

  final ChatSecretStorage _secretStorage;
  final SharedPreferences? _providedPreferences;
  final Future<Directory> Function() _directoryProvider;
  final int configuredRelayPort;
  final List<ChatParticipant> _participants = [];
  final List<ChatConversation> _conversations = [];
  final List<ChatMessage> _messages = [];
  final List<Map<String, dynamic>> _authorizedDevices = [];
  final Map<String, List<DateTime>> _pairAttempts = {};
  final Expando<bool> _respondedRequests = Expando<bool>();

  SharedPreferences? _preferences;
  File? _stateFile;
  HttpServer? _server;
  ChatIdentity? _identity;
  Uri? _relayUri;
  String? _deviceId;
  String? _token;
  String? _pairingCode;
  String? _lastError;
  bool _initialized = false;
  bool _isRelayHost = false;
  bool _ownsRelayData = false;
  bool _syncInProgress = false;
  Future<void> _requestQueue = Future<void>.value();
  Future<void> _persistQueue = Future<void>.value();

  List<ChatParticipant> get participants => List.unmodifiable(_participants);
  List<ChatConversation> get conversations {
    final identityId = _identity?.id;
    final visible = _ownsRelayData && identityId != null
        ? _conversations.where((item) => item.memberIds.contains(identityId))
        : _conversations;
    return List.unmodifiable(visible);
  }

  List<ChatMessage> get messages {
    final visibleConversationIds = conversations.map((item) => item.id).toSet();
    return List.unmodifiable(
      _messages.where(
        (message) => visibleConversationIds.contains(message.conversationId),
      ),
    );
  }

  bool get isRelayHost => _isRelayHost;
  bool get ownsRelayData => _ownsRelayData;
  bool get isConnected => _isRelayHost || (_relayUri != null && _token != null);
  int? get relayPort => _server?.port;
  String? get pairingCode => _isRelayHost ? _pairingCode : null;
  String? get lastError => _lastError;
  String? get relayHost => _relayUri?.host;

  Future<void> initialize(ChatIdentity identity) async {
    if (_initialized) {
      final identityChanged = _identity?.id != identity.id;
      _identity = identity;
      if (identityChanged && !_ownsRelayData) {
        final host = _preferences?.getString(_relayHostKey);
        final port = _preferences?.getInt(_relayPortKey);
        if (host != null && port != null) {
          await _secretStorage.delete('$_tokenPrefix$host:$port');
        }
        await _preferences?.remove(_relayHostKey);
        await _preferences?.remove(_relayPortKey);
        _relayUri = null;
        _token = null;
        _participants.clear();
        _conversations.clear();
        _messages.clear();
      }
      _upsertParticipant(identity);
      if (identityChanged && _ownsRelayData) await _ensureHostDeviceToken();
      await _persist();
      notifyListeners();
      return;
    }

    _identity = identity;
    _preferences =
        _providedPreferences ?? await SharedPreferences.getInstance();
    _deviceId = _preferences!.getString(_deviceIdKey) ?? _newId();
    await _preferences!.setString(_deviceIdKey, _deviceId!);

    final directory = await _directoryProvider();
    await directory.create(recursive: true);
    _stateFile = File(
      '${directory.path}${Platform.pathSeparator}apc_communications.json',
    );
    if (await _stateFile!.exists()) {
      final decoded = jsonDecode(await _stateFile!.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'Le fichier local de messagerie est invalide.',
        );
      }
      _restoreState(decoded);
    }

    final savedHost = _preferences!.getString(_relayHostKey);
    final savedPort = _preferences!.getInt(_relayPortKey);
    if (savedHost != null && savedPort != null) {
      _relayUri = Uri(scheme: 'http', host: savedHost, port: savedPort);
      _token = await _secretStorage.read('$_tokenPrefix$savedHost:$savedPort');
    }
    _upsertParticipant(identity);
    _initialized = true;
    await _persist();
    notifyListeners();
  }

  Future<String> startRelay() async {
    _ensureInitialized();
    if (_server != null) return _pairingCode!;

    _pairingCode = _newPairingCode();
    await _secretStorage.write(_pairingCodeKey, _pairingCode!);

    _ownsRelayData = true;
    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      configuredRelayPort,
      shared: true,
    );
    _server = server;
    _isRelayHost = true;
    _relayUri = Uri(scheme: 'http', host: '127.0.0.1', port: server.port);
    await _ensureHostDeviceToken();
    _upsertParticipant(_identity!);
    await _persist();
    server.listen(
      _queueRequest,
      onError: (Object error, StackTrace stackTrace) {
        _setError('Le relais local a rencontré une erreur : $error');
        debugPrint('Erreur relais APC : $error\n$stackTrace');
      },
    );
    _lastError = null;
    notifyListeners();
    return _pairingCode!;
  }

  Future<void> stopRelay() async {
    final server = _server;
    _server = null;
    _isRelayHost = false;
    if (server != null) await server.close(force: true);
    _relayUri = null;
    _token = null;
    notifyListeners();
  }

  Future<List<String>> localAddresses() async {
    final addresses = <String>{};
    for (final interface in await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    )) {
      for (final address in interface.addresses) {
        if (_isPrivateIpv4(address)) addresses.add(address.address);
      }
    }
    return addresses.toList()..sort();
  }

  Future<void> connectToRelay({
    required String host,
    required String pairingCode,
    int? port,
  }) async {
    _ensureInitialized();
    if (_ownsRelayData && !_isRelayHost) {
      throw StateError(
        'Ce poste conserve les données du relais local et ne peut pas rejoindre un autre relais.',
      );
    }
    final address = InternetAddress.tryParse(host.trim());
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        !_isPrivateIpv4(address)) {
      throw const FormatException(
        'Saisissez une adresse IPv4 privée du poste relais.',
      );
    }
    if (pairingCode.trim().isEmpty) {
      throw const FormatException(
        'Saisissez le code affiché sur le poste relais.',
      );
    }

    final relayPort = port ?? configuredRelayPort;
    final uri = Uri(scheme: 'http', host: address.address, port: relayPort);
    final result = await _request(
      uri,
      'POST',
      '/pair',
      body: {
        'pairing_code': pairingCode.trim(),
        'device_id': _deviceId,
        'user_id': _identity!.id,
        'name': _identity!.name,
        'role': _identity!.role,
      },
    );
    final token = result['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const FormatException('Le relais n’a pas renvoyé de jeton valide.');
    }

    _relayUri = uri;
    _token = token;
    _isRelayHost = false;
    await _preferences!.setString(_relayHostKey, address.address);
    await _preferences!.setInt(_relayPortKey, relayPort);
    await _secretStorage.write(
      '$_tokenPrefix${address.address}:$relayPort',
      token,
    );
    _lastError = null;
    await sync();
  }

  Future<void> disconnect() async {
    if (_isRelayHost) return;
    final host = _preferences?.getString(_relayHostKey);
    final port = _preferences?.getInt(_relayPortKey);
    _relayUri = null;
    _token = null;
    await _preferences?.remove(_relayHostKey);
    await _preferences?.remove(_relayPortKey);
    if (host != null && port != null) {
      await _secretStorage.delete('$_tokenPrefix$host:$port');
    }
    notifyListeners();
  }

  Future<void> sync() async {
    _ensureInitialized();
    if (_syncInProgress) return;
    _syncInProgress = true;
    try {
      await _sync();
    } finally {
      _syncInProgress = false;
    }
  }

  Future<void> _sync() async {
    if (_isRelayHost) {
      await _uploadPendingMessages();
      return;
    }
    final uri = _relayUri;
    final token = _token;
    if (uri == null || token == null) {
      _setError('Aucun relais local n’est connecté.');
      return;
    }

    try {
      await _uploadPendingMessages();
      final state = await _request(uri, 'GET', '/snapshot', token: token);
      _applySnapshot(state);
      _lastError = null;
      await _persist();
      notifyListeners();
    } on Object catch (error) {
      _setError('Synchronisation impossible : $error');
    }
  }

  Future<ChatConversation> createConversation({
    required List<int> memberIds,
    required String name,
  }) async {
    _ensureInitialized();
    final uniqueMembers = {...memberIds, _identity!.id}.toList()..sort();
    if (uniqueMembers.length < 2) {
      throw const FormatException('Sélectionnez au moins une autre personne.');
    }
    if (!isConnected) {
      throw StateError(
        'Connectez-vous au relais avant de créer une conversation.',
      );
    }

    final isGroup = uniqueMembers.length > 2;
    final body = {
      'member_ids': uniqueMembers,
      'name': name.trim(),
      'is_group': isGroup,
    };
    if (_isRelayHost) {
      return _createConversationOnRelay(_identity!.id, body);
    }
    final result = await _request(
      _relayUri!,
      'POST',
      '/conversations',
      token: _token,
      body: body,
    );
    final conversation = ChatConversation.fromJson(
      result['conversation'] as Map<String, dynamic>,
    );
    _replaceConversation(conversation);
    await _persist();
    notifyListeners();
    return conversation;
  }

  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String text,
  }) async {
    _ensureInitialized();
    final value = text.trim();
    if (value.isEmpty || value.length > 4000) {
      throw const FormatException(
        'Le message doit contenir de 1 à 4 000 caractères.',
      );
    }
    final message = ChatMessage(
      id: _newId(),
      conversationId: conversationId,
      senderId: _identity!.id,
      senderName: _identity!.name,
      text: value,
      createdAt: DateTime.now().toUtc(),
      pending: true,
    );
    _messages.add(message);
    await _persist();
    notifyListeners();
    await _uploadPendingMessages();
    return _messages.firstWhere((item) => item.id == message.id);
  }

  Future<void> markRead(String conversationId) async {
    if (!isConnected) return;
    if (_isRelayHost) {
      await _markReadOnRelay(_identity!.id, conversationId);
      return;
    }
    await _request(
      _relayUri!,
      'POST',
      '/read',
      token: _token,
      body: {'conversation_id': conversationId},
    );
    await sync();
  }

  Future<void> deleteMessage(String messageId) async {
    if (!isConnected) {
      throw StateError('Connectez-vous au relais pour supprimer ce message.');
    }
    if (_isRelayHost) {
      await _deleteMessageOnRelay(_identity!.id, messageId);
      return;
    }
    await _request(
      _relayUri!,
      'POST',
      '/delete',
      token: _token,
      body: {'message_id': messageId},
    );
    await sync();
  }

  Future<void> _uploadPendingMessages() async {
    if (_isRelayHost) {
      final pending = _messages
          .where(
            (message) => message.pending && message.senderId == _identity!.id,
          )
          .toList();
      for (final message in pending) {
        final saved = await _sendMessageOnRelay(
          _identity!.id,
          message.toJson(),
        );
        _replaceMessage(saved);
      }
      await _persist();
      return;
    }
    final uri = _relayUri;
    final token = _token;
    if (uri == null || token == null) return;

    for (final message in _messages.where((item) => item.pending).toList()) {
      try {
        final response = await _request(
          uri,
          'POST',
          '/messages',
          token: token,
          body: message.toJson(),
        );
        _replaceMessage(
          ChatMessage.fromJson(response['message'] as Map<String, dynamic>),
        );
      } on Object catch (error) {
        _setError('Message en attente d’envoi : $error');
        break;
      }
    }
    await _persist();
  }

  void _queueRequest(HttpRequest request) {
    _requestQueue = _requestQueue.then((_) => _handleRequest(request));
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final remoteAddress = request.connectionInfo?.remoteAddress;
      if (remoteAddress == null || !_isPrivateIpv4(remoteAddress)) {
        await _respond(request, HttpStatus.forbidden, {
          'error':
              'Le relais accepte uniquement les connexions du réseau local.',
        });
        return;
      }
      if (request.method == 'GET' && request.uri.path == '/health') {
        await _respond(request, HttpStatus.ok, {'service': 'apc-chat-v1'});
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/pair') {
        await _handlePair(request);
        return;
      }

      final userId = await _authenticatedUserId(request);
      if (userId == null) {
        await _respond(request, HttpStatus.unauthorized, {
          'error': 'Authentification du poste refusée.',
        });
        return;
      }

      switch ('${request.method} ${request.uri.path}') {
        case 'GET /snapshot':
          await _respond(request, HttpStatus.ok, _snapshotFor(userId));
          return;
        case 'POST /conversations':
          final body = await _readBody(request);
          final conversation = await _createConversationOnRelay(userId, body);
          await _respond(request, HttpStatus.created, {
            'conversation': conversation.toJson(),
          });
          return;
        case 'POST /messages':
          final body = await _readBody(request);
          final message = await _sendMessageOnRelay(userId, body);
          await _respond(request, HttpStatus.created, {
            'message': message.toJson(),
          });
          return;
        case 'POST /read':
          final body = await _readBody(request);
          await _markReadOnRelay(
            userId,
            body['conversation_id'] as String? ?? '',
          );
          await _respond(request, HttpStatus.ok, {'success': true});
          return;
        case 'POST /delete':
          final body = await _readBody(request);
          await _deleteMessageOnRelay(
            userId,
            body['message_id'] as String? ?? '',
          );
          await _respond(request, HttpStatus.ok, {'success': true});
          return;
        default:
          await _respond(request, HttpStatus.notFound, {
            'error': 'Route de messagerie introuvable.',
          });
          return;
      }
    } on _ChatRequestException catch (error) {
      await _respond(request, error.statusCode, {'error': error.message});
    } on FormatException catch (error) {
      await _respond(request, HttpStatus.badRequest, {'error': error.message});
    } on Object catch (error, stackTrace) {
      debugPrint('Erreur du relais de messagerie : $error\n$stackTrace');
      if (_respondedRequests[request] != true) {
        await _respond(request, HttpStatus.internalServerError, {
          'error': 'Erreur interne du relais local.',
        });
      }
    }
  }

  Future<void> _handlePair(HttpRequest request) async {
    final address = request.connectionInfo?.remoteAddress.address ?? '';
    final attempts = _pairAttempts.putIfAbsent(address, () => []);
    final cutoff = DateTime.now().subtract(const Duration(minutes: 1));
    attempts.removeWhere((attempt) => attempt.isBefore(cutoff));
    if (attempts.length >= 5) {
      throw _ChatRequestException(
        HttpStatus.tooManyRequests,
        'Trop de tentatives. Réessayez dans une minute.',
      );
    }
    attempts.add(DateTime.now());
    final body = await _readBody(request);
    final code = body['pairing_code'];
    if (code is! String || code != _pairingCode) {
      throw _ChatRequestException(
        HttpStatus.forbidden,
        'Code de relais incorrect.',
      );
    }
    final deviceId = body['device_id'];
    final userId = body['user_id'];
    final name = body['name'];
    final role = body['role'];
    if (deviceId is! String ||
        deviceId.isEmpty ||
        userId is! int ||
        userId <= 0 ||
        name is! String ||
        name.trim().isEmpty ||
        role is! String) {
      throw const FormatException('Identité du poste invalide.');
    }
    _upsertParticipant(ChatIdentity(id: userId, name: name.trim(), role: role));
    final token = _newId();
    final tokenHash = await _hashToken(token);
    _authorizedDevices.removeWhere((device) => device['device_id'] == deviceId);
    _authorizedDevices.add({
      'device_id': deviceId,
      'user_id': userId,
      'token_hash': tokenHash,
    });
    await _persist();
    await _respond(request, HttpStatus.ok, {'token': token});
  }

  Future<int?> _authenticatedUserId(HttpRequest request) async {
    final token = request.headers.value('x-apc-chat-token');
    if (token == null || token.isEmpty) return null;
    final hash = await _hashToken(token);
    for (final device in _authorizedDevices) {
      if (device['token_hash'] == hash) return device['user_id'] as int;
    }
    return null;
  }

  Future<ChatConversation> _createConversationOnRelay(
    int creatorId,
    Map<String, dynamic> body,
  ) async {
    final memberValues = body['member_ids'];
    if (memberValues is! List ||
        memberValues.length < 2 ||
        memberValues.length > 20) {
      throw const FormatException(
        'Une conversation doit réunir de 2 à 20 personnes.',
      );
    }
    final memberIds = memberValues.whereType<int>().toSet().toList()..sort();
    if (memberIds.length != memberValues.length ||
        !memberIds.contains(creatorId)) {
      throw const FormatException('La liste des participants est invalide.');
    }
    if (memberIds.any(
      (id) => !_participants.any((participant) => participant.id == id),
    )) {
      throw const FormatException(
        'Tous les participants doivent être connectés au relais au moins une fois.',
      );
    }
    final isGroup = memberIds.length > 2;
    final name = (body['name'] as String? ?? '').trim();
    if (isGroup && name.isEmpty) {
      throw const FormatException('Donnez un nom au groupe.');
    }
    final directId = 'direct-${memberIds.join('-')}';
    final existing = _conversations.where(
      (conversation) => !isGroup && conversation.id == directId,
    );
    if (existing.isNotEmpty) return existing.first;

    final conversation = ChatConversation(
      id: isGroup ? _newId() : directId,
      name: isGroup
          ? name
          : _participants
                .firstWhere((participant) => participant.id != creatorId)
                .name,
      isGroup: isGroup,
      memberIds: memberIds,
      createdAt: DateTime.now().toUtc(),
    );
    _conversations.add(conversation);
    await _persist();
    notifyListeners();
    return conversation;
  }

  Future<ChatMessage> _sendMessageOnRelay(
    int senderId,
    Map<String, dynamic> body,
  ) async {
    final id = body['id'] as String? ?? '';
    final conversationId = body['conversation_id'] as String? ?? '';
    final text = body['text'] as String? ?? '';
    final conversation = _conversations.where(
      (item) => item.id == conversationId,
    );
    if (id.isEmpty ||
        conversation.isEmpty ||
        !conversation.first.memberIds.contains(senderId)) {
      throw const FormatException('Conversation ou message invalide.');
    }
    final existing = _messages.where((message) => message.id == id);
    if (existing.isNotEmpty) {
      if (existing.first.senderId != senderId) {
        throw const FormatException('Identifiant de message déjà utilisé.');
      }
      return existing.first.copyWith(pending: false);
    }
    if (text.trim().isEmpty || text.length > 4000) {
      throw const FormatException(
        'Le message doit contenir de 1 à 4 000 caractères.',
      );
    }
    final participant = _participants.firstWhere((item) => item.id == senderId);
    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: participant.name,
      text: text.trim(),
      createdAt: DateTime.now().toUtc(),
    );
    _messages.add(message);
    await _persist();
    notifyListeners();
    return message;
  }

  Future<void> _markReadOnRelay(int userId, String conversationId) async {
    final index = _conversations.indexWhere(
      (item) => item.id == conversationId,
    );
    if (index < 0 || !_conversations[index].memberIds.contains(userId)) {
      throw const FormatException('Conversation introuvable.');
    }
    _conversations[index] = _conversations[index].withReadAt(
      userId,
      DateTime.now().toUtc(),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> _deleteMessageOnRelay(int userId, String messageId) async {
    final index = _messages.indexWhere((item) => item.id == messageId);
    if (index < 0 || _messages[index].senderId != userId) {
      throw const FormatException('Seul l’auteur peut supprimer son message.');
    }
    _messages[index] = _messages[index].copyWith(deleted: true, pending: false);
    await _persist();
    notifyListeners();
  }

  Map<String, dynamic> _snapshotFor(int userId) {
    final conversations = _conversations
        .where((conversation) => conversation.memberIds.contains(userId))
        .toList();
    final conversationIds = conversations.map((item) => item.id).toSet();
    return {
      'participants': _participants.map((item) => item.toJson()).toList(),
      'conversations': conversations.map((item) => item.toJson()).toList(),
      'messages': _messages
          .where((message) => conversationIds.contains(message.conversationId))
          .map((item) => item.copyWith(pending: false).toJson())
          .toList(),
    };
  }

  void _applySnapshot(Map<String, dynamic> state) {
    final pendingMessages = _messages
        .where((message) => message.pending)
        .toList();
    _participants
      ..clear()
      ..addAll(
        (state['participants'] as List).map(
          (item) => ChatParticipant.fromJson(item as Map<String, dynamic>),
        ),
      );
    _conversations
      ..clear()
      ..addAll(
        (state['conversations'] as List).map(
          (item) => ChatConversation.fromJson(item as Map<String, dynamic>),
        ),
      );
    _messages
      ..clear()
      ..addAll(
        (state['messages'] as List).map(
          (item) => ChatMessage.fromJson(item as Map<String, dynamic>),
        ),
      );
    for (final pending in pendingMessages) {
      if (!_messages.any((message) => message.id == pending.id)) {
        _messages.add(pending);
      }
    }
    _ownsRelayData = false;
  }

  void _restoreState(Map<String, dynamic> state) {
    _participants.addAll(
      (state['participants'] as List? ?? const []).map(
        (item) => ChatParticipant.fromJson(item as Map<String, dynamic>),
      ),
    );
    _conversations.addAll(
      (state['conversations'] as List? ?? const []).map(
        (item) => ChatConversation.fromJson(item as Map<String, dynamic>),
      ),
    );
    _messages.addAll(
      (state['messages'] as List? ?? const []).map(
        (item) => ChatMessage.fromJson(item as Map<String, dynamic>),
      ),
    );
    _authorizedDevices.addAll(
      (state['devices'] as List? ?? const []).map(
        (item) => Map<String, dynamic>.from(item as Map),
      ),
    );
    _ownsRelayData = state['relay_owner'] as bool? ?? false;
  }

  Future<void> _persist() async {
    final file = _stateFile;
    if (file == null) return;
    final contents = jsonEncode({
      'participants': _participants.map((item) => item.toJson()).toList(),
      'conversations': _conversations.map((item) => item.toJson()).toList(),
      'messages': _messages.map((item) => item.toJson()).toList(),
      'devices': _authorizedDevices,
      'relay_owner': _ownsRelayData,
    });
    _persistQueue = _persistQueue.then(
      (_) => file.writeAsString(contents, flush: true),
    );
    await _persistQueue;
  }

  Future<Map<String, dynamic>> _request(
    Uri baseUri,
    String method,
    String path, {
    String? token,
    Map<String, dynamic>? body,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.openUrl(method, baseUri.resolve(path));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (token != null) request.headers.set('x-apc-chat-token', token);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final responseBody = await utf8.decoder.bind(response).join();
      final decoded = responseBody.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(responseBody) as Map<String, dynamic>;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          decoded['error'] as String? ??
              'Erreur du relais (${response.statusCode}).',
        );
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _readBody(HttpRequest request) async {
    final bytes = BytesBuilder();
    await for (final chunk in request) {
      if (bytes.length + chunk.length > 32768) {
        throw const FormatException('Requête trop volumineuse.');
      }
      bytes.add(chunk);
    }
    final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format de requête invalide.');
    }
    return decoded;
  }

  Future<void> _respond(
    HttpRequest request,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    _respondedRequests[request] = true;
    request.response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.json
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..write(jsonEncode(body));
    await request.response.close();
  }

  Future<void> _ensureHostDeviceToken() async {
    final tokenKey = '$_tokenPrefix${_deviceId!}:relay';
    _token = await _secretStorage.read(tokenKey);
    if (_token == null) {
      _token = _newId();
      await _secretStorage.write(tokenKey, _token!);
    }
    final tokenHash = await _hashToken(_token!);
    _authorizedDevices.removeWhere(
      (device) => device['device_id'] == _deviceId,
    );
    _authorizedDevices.add({
      'device_id': _deviceId,
      'user_id': _identity!.id,
      'token_hash': tokenHash,
    });
  }

  void _upsertParticipant(ChatIdentity identity) {
    final index = _participants.indexWhere((item) => item.id == identity.id);
    final participant = ChatParticipant(
      id: identity.id,
      name: identity.name,
      role: identity.role,
    );
    if (index < 0) {
      _participants.add(participant);
    } else {
      _participants[index] = participant;
    }
  }

  void _replaceConversation(ChatConversation conversation) {
    final index = _conversations.indexWhere(
      (item) => item.id == conversation.id,
    );
    if (index < 0) {
      _conversations.add(conversation);
    } else {
      _conversations[index] = conversation;
    }
  }

  void _replaceMessage(ChatMessage message) {
    final index = _messages.indexWhere((item) => item.id == message.id);
    if (index < 0) {
      _messages.add(message);
    } else {
      _messages[index] = message;
    }
  }

  void _setError(String message) {
    _lastError = message;
    notifyListeners();
  }

  Future<String> _hashToken(String token) async {
    final digest = await Sha256().hash(utf8.encode(token));
    return base64UrlEncode(digest.bytes);
  }

  String _newPairingCode() =>
      List.generate(8, (_) => Random.secure().nextInt(10)).join();

  String _newId() {
    final random = Random.secure();
    return '${DateTime.now().microsecondsSinceEpoch}-${random.nextInt(1 << 32)}';
  }

  bool _isPrivateIpv4(InternetAddress address) {
    final bytes = address.rawAddress;
    return bytes[0] == 10 ||
        bytes[0] == 127 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168);
  }

  void _ensureInitialized() {
    if (!_initialized || _identity == null) {
      throw StateError('La messagerie locale n’est pas initialisée.');
    }
  }

  @override
  Future<void> dispose() async {
    final server = _server;
    _server = null;
    if (server != null) await server.close(force: true);
    super.dispose();
  }
}

class _ChatRequestException implements Exception {
  const _ChatRequestException(this.statusCode, this.message);

  final int statusCode;
  final String message;
}
