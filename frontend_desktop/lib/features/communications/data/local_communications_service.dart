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
    this.isOnline = false,
  });

  final int id;
  final String name;
  final String role;
  final bool isOnline;

  factory ChatParticipant.fromJson(Map<String, dynamic> json) =>
      ChatParticipant(
        id: json['id'] as int,
        name: json['name'] as String,
        role: json['role'] as String,
        isOnline: json['is_online'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'role': role,
    'is_online': isOnline,
  };
}

class ChatReference {
  const ChatReference({
    required this.type,
    required this.label,
    this.entityId,
    this.details = const {},
  });

  final String type;
  final String label;
  final int? entityId;
  final Map<String, String> details;

  factory ChatReference.fromJson(Map<String, dynamic> json) => ChatReference(
    type: json['type'] as String,
    label: json['label'] as String,
    entityId: json['entity_id'] as int?,
    details: (json['details'] as Map<String, dynamic>? ?? {}).map(
      (key, value) => MapEntry(key, value.toString()),
    ),
  );

  Map<String, dynamic> toJson() => {
    'type': type,
    'label': label,
    if (entityId != null) 'entity_id': entityId,
    if (details.isNotEmpty) 'details': details,
  };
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
    this.hasAudio = false,
    this.audioDurationMs = 0,
    this.reference,
  });

  final String id;
  final String conversationId;
  final int senderId;
  final String senderName;
  final String text;
  final DateTime createdAt;
  final bool deleted;
  final bool pending;
  final bool hasAudio;
  final int audioDurationMs;
  final ChatReference? reference;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    conversationId: json['conversation_id'] as String,
    senderId: json['sender_id'] as int,
    senderName: json['sender_name'] as String,
    text: json['text'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    deleted: json['deleted'] as bool? ?? false,
    pending: json['pending'] as bool? ?? false,
    hasAudio: json['has_audio'] as bool? ?? false,
    audioDurationMs: json['audio_duration_ms'] as int? ?? 0,
    reference: json['reference'] is Map<String, dynamic>
        ? ChatReference.fromJson(json['reference'] as Map<String, dynamic>)
        : null,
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
    'has_audio': hasAudio,
    'audio_duration_ms': audioDurationMs,
    if (reference != null) 'reference': reference!.toJson(),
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
    hasAudio: hasAudio,
    audioDurationMs: audioDurationMs,
    reference: reference,
  );
}

class PendingChatDevice {
  const PendingChatDevice({
    required this.requestId,
    required this.deviceId,
    required this.userId,
    required this.name,
    required this.role,
    required this.requestedAt,
  });

  final String requestId;
  final String deviceId;
  final int userId;
  final String name;
  final String role;
  final DateTime requestedAt;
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
    this.discoveryBroadcastAddresses,
    this.discoveryScanAddresses,
    this.configuredRelayPort = 45733,
    this.discoveryPort = 45734,
  }) : _secretStorage = secretStorage ?? const _PlatformChatSecretStorage(),
       _providedPreferences = preferences,
       _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static final LocalCommunicationsService instance =
      LocalCommunicationsService();
  static const _deviceIdKey = 'apc_local_chat_device_id';
  static const _relayHostKey = 'apc_local_chat_relay_host';
  static const _relayPortKey = 'apc_local_chat_relay_port';
  static const _relayIdKey = 'apc_local_chat_relay_id';
  static const _pendingRequestIdKey = 'apc_local_chat_pending_request_id';
  static const _pairingCodeKey = 'apc_local_chat_pairing_code';
  static const _tokenPrefix = 'apc_local_chat_token_';
  static const protocolMarker = 'apc-local-chat-v1';
  static const _audioMaxBytes = 3 * 1024 * 1024;
  static const _maxTcpScanAddresses = 1024;
  static const maxVoiceMessageDurationMs = 5 * 60 * 1000;
  static const _onlineWindow = Duration(seconds: 25);

  final ChatSecretStorage _secretStorage;
  final SharedPreferences? _providedPreferences;
  final Future<Directory> Function() _directoryProvider;
  final List<InternetAddress>? discoveryBroadcastAddresses;
  final List<String>? discoveryScanAddresses;
  final int configuredRelayPort;
  final int discoveryPort;
  final List<ChatParticipant> _participants = [];
  final List<ChatConversation> _conversations = [];
  final List<ChatMessage> _messages = [];
  final List<Map<String, dynamic>> _authorizedDevices = [];
  final Map<String, List<DateTime>> _pairAttempts = {};
  final Map<String, PendingChatDevice> _pendingPairings = {};
  final Map<String, String> _issuedPairTokens = {};
  final Expando<bool> _respondedRequests = Expando<bool>();

  SharedPreferences? _preferences;
  File? _stateFile;
  Directory? _audioDirectory;
  HttpServer? _server;
  RawDatagramSocket? _discoverySocket;
  StreamSubscription<RawSocketEvent>? _discoverySubscription;
  Timer? _automationTimer;
  ChatIdentity? _identity;
  Uri? _relayUri;
  String? _deviceId;
  String? _relayInstanceId;
  String? _pendingRelayId;
  String? _token;
  String? _pairingCode;
  String? _lastError;
  String? _connectionStatus;
  bool _initialized = false;
  bool _isRelayHost = false;
  bool _ownsRelayData = false;
  bool _syncInProgress = false;
  bool _automationInProgress = false;
  bool _backgroundEnabled = false;
  bool _sessionActivated = false;
  bool _initialDiscoveryPending = true;
  bool _manualRelayStopped = false;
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
  bool get sessionActivated => _sessionActivated;
  int? get relayPort => _server?.port;
  String? get pairingCode => _isRelayHost ? _pairingCode : null;
  String? get lastError => _lastError;
  String? get relayHost => _relayUri?.host;
  String? get connectionStatus => _connectionStatus;
  List<PendingChatDevice> get pendingDevices =>
      List.unmodifiable(_pendingPairings.values);
  int get pendingApprovalCount => _pendingPairings.length;
  int get unreadMessageCount {
    final userId = _identity?.id;
    if (userId == null) return 0;
    return conversations.fold<int>(0, (total, conversation) {
      final lastRead = conversation.lastReadAt[userId];
      return total +
          _messages.where((message) {
            return message.conversationId == conversation.id &&
                message.senderId != userId &&
                !message.deleted &&
                (lastRead == null || message.createdAt.isAfter(lastRead));
          }).length;
    });
  }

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
    _relayInstanceId = _preferences!.getString(_relayIdKey) ?? _newId();
    await _preferences!.setString(_relayIdKey, _relayInstanceId!);

    final directory = await _directoryProvider();
    await directory.create(recursive: true);
    _audioDirectory = Directory(
      '${directory.path}${Platform.pathSeparator}apc_communications_audio',
    );
    await _audioDirectory!.create(recursive: true);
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

    _manualRelayStopped = false;
    _pairingCode = _newPairingCode();
    await _secretStorage.write(_pairingCodeKey, _pairingCode!);

    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      configuredRelayPort,
    );
    try {
      await _startDiscoveryResponder();
    } on Object {
      await server.close(force: true);
      rethrow;
    }
    _server = server;
    _isRelayHost = true;
    _ownsRelayData = true;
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
    _connectionStatus = 'Ce poste héberge les conversations.';
    notifyListeners();
    return _pairingCode!;
  }

  Future<void> stopRelay({bool pauseAutomatic = false}) async {
    final server = _server;
    _server = null;
    _isRelayHost = false;
    _discoverySocket?.close();
    _discoverySocket = null;
    if (server != null) await server.close(force: true);
    _relayUri = null;
    _token = null;
    _pendingRelayId = null;
    _connectionStatus = 'Relais local arrêté sur ce poste.';
    if (pauseAutomatic) _manualRelayStopped = true;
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

  Future<void> startAutomaticConnection() async {
    _ensureInitialized();
    _sessionActivated = true;
    _backgroundEnabled = true;
    _manualRelayStopped = false;
    if (_automationTimer != null) return;
    _initialDiscoveryPending = true;
    _automationTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(_connectAutomatically());
    });
    await _connectAutomatically();
  }

  Future<void> stopAutomaticConnection({bool resetSession = false}) async {
    _backgroundEnabled = false;
    _automationTimer?.cancel();
    _automationTimer = null;
    _initialDiscoveryPending = true;
    if (resetSession) _sessionActivated = false;
    _discoverySubscription?.cancel();
    _discoverySubscription = null;
    _discoverySocket?.close();
    _discoverySocket = null;
    final server = _server;
    _server = null;
    _isRelayHost = false;
    if (server != null) await server.close(force: true);
    _relayUri = null;
    _token = null;
    _pendingRelayId = null;
    _connectionStatus = 'Communication locale désactivée.';
    notifyListeners();
  }

  Future<void> requestApproval({
    required String host,
    required int port,
  }) async {
    _ensureInitialized();
    final address = InternetAddress.tryParse(host.trim());
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        !_isPrivateIpv4(address)) {
      throw const FormatException('Adresse locale invalide.');
    }

    final uri = Uri(scheme: 'http', host: address.address, port: port);
    final requestId =
        _preferences!.getString(_pendingRequestIdKey) ?? _newSecret();
    await _preferences!.setString(_pendingRequestIdKey, requestId);
    final response = await _request(
      uri,
      'POST',
      '/pair/request',
      body: {
        'protocol': protocolMarker,
        'request_id': requestId,
        'device_id': _deviceId,
        'user_id': _identity!.id,
        'name': _identity!.name,
        'role': _identity!.role,
      },
    );
    final token =
        response['token'] as String? ??
        (await _request(
              uri,
              'POST',
              '/pair/status',
              body: {'request_id': requestId, 'device_id': _deviceId},
            ))['token']
            as String?;
    if (token == null || token.isEmpty) {
      _relayUri = uri;
      _pendingRelayId = response['relay_id'] as String?;
      _connectionStatus = 'Autorisation demandée au poste relais.';
      notifyListeners();
      return;
    }
    await _saveRelayConnection(
      uri: uri,
      relayId: response['relay_id'] as String?,
      token: token,
    );
    await sync();
  }

  Future<void> approvePendingDevice(String requestId) async {
    _ensureInitialized();
    if (!_isRelayHost) {
      throw StateError('Seul le poste relais peut autoriser un appareil.');
    }
    final pending = _pendingPairings[requestId];
    if (pending == null) {
      throw StateError('Cette demande de connexion n’est plus disponible.');
    }
    final token = _newSecret();
    final tokenHash = await _hashToken(token);
    _authorizedDevices.removeWhere(
      (device) => device['device_id'] == pending.deviceId,
    );
    _authorizedDevices.add({
      'device_id': pending.deviceId,
      'user_id': pending.userId,
      'token_hash': tokenHash,
      'last_seen_at': null,
    });
    _upsertParticipant(
      ChatIdentity(id: pending.userId, name: pending.name, role: pending.role),
    );
    _issuedPairTokens[requestId] = token;
    await _persist();
    notifyListeners();
  }

  void rejectPendingDevice(String requestId) {
    if (_pendingPairings.remove(requestId) != null) notifyListeners();
  }

  Future<File> audioFileFor(ChatMessage message) async {
    _ensureInitialized();
    final file = _audioFile(message.id);
    for (var attempt = 0; attempt < 4; attempt++) {
      if (await file.exists()) {
        if (await file.length() > 0) return file;
        await file.delete();
      }
      if (_isRelayHost || _relayUri == null || _token == null) {
        throw StateError('Le message vocal n’est pas encore disponible.');
      }
      if (await _downloadAudio(message) &&
          await file.exists() &&
          await file.length() > 0) {
        return file;
      }
      if (attempt < 3) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    throw StateError('Le message vocal n’est pas encore disponible.');
  }

  String newVoiceRecordingPath() =>
      '${_audioDirectory!.path}${Platform.pathSeparator}recording-${_newId()}.m4a';

  Future<ChatMessage> sendVoiceMessage({
    required String conversationId,
    required File source,
    required int durationMs,
    ChatReference? reference,
  }) async {
    _ensureInitialized();
    if (durationMs < 1 || durationMs > maxVoiceMessageDurationMs) {
      throw const FormatException(
        'Un message vocal ne peut pas dépasser 5 minutes.',
      );
    }
    if (!await source.exists()) {
      throw StateError('Le fichier du message vocal est introuvable.');
    }
    final size = await source.length();
    if (size == 0 || size > _audioMaxBytes) {
      throw const FormatException('Le message vocal doit faire moins de 3 Mo.');
    }
    final message = ChatMessage(
      id: _newId(),
      conversationId: conversationId,
      senderId: _identity!.id,
      senderName: _identity!.name,
      text: '',
      createdAt: DateTime.now().toUtc(),
      pending: true,
      hasAudio: true,
      audioDurationMs: durationMs,
      reference: reference,
    );
    await source.copy(_audioFile(message.id).path);
    _messages.add(message);
    await _persist();
    notifyListeners();
    await _uploadPendingMessages();
    return _messages.firstWhere((item) => item.id == message.id);
  }

  Future<void> _connectAutomatically() async {
    if (_automationInProgress ||
        !_initialized ||
        !_backgroundEnabled ||
        _manualRelayStopped ||
        _identity == null) {
      return;
    }
    _automationInProgress = true;
    try {
      if (_isRelayHost) {
        _connectionStatus = 'Connecté au réseau local.';
        await sync();
        return;
      }

      if (_relayUri != null && _token == null) {
        await _checkPendingApproval();
        return;
      }

      final savedUri = _relayUri;
      final savedToken = _token;
      if (!_initialDiscoveryPending && savedUri != null && savedToken != null) {
        try {
          final snapshot = await _request(
            savedUri,
            'GET',
            '/snapshot',
            token: savedToken,
          );
          _applySnapshot(snapshot);
          await _uploadPendingMessages();
          await _downloadMissingAudio();
          _connectionStatus = 'Connecté au réseau local.';
          _lastError = null;
          await _persist();
          notifyListeners();
          return;
        } on Object {
          _relayUri = null;
          _token = null;
        }
      }

      _connectionStatus = 'Recherche des autres postes…';
      notifyListeners();
      final relay = await _discoverRelay(
        includeTcpScan: _initialDiscoveryPending,
      );
      if (relay != null) {
        _initialDiscoveryPending = false;
        await _joinDiscoveredRelay(relay);
        return;
      }

      _connectionStatus = 'Aucun relais trouvé : nouvelle vérification…';
      notifyListeners();
      await Future<void>.delayed(
        Duration(milliseconds: 400 + Random.secure().nextInt(1100)),
      );
      if (!_backgroundEnabled || _manualRelayStopped) return;
      final relayAfterElectionDelay = await _discoverRelay(
        includeTcpScan: _initialDiscoveryPending,
      );
      if (relayAfterElectionDelay != null) {
        _initialDiscoveryPending = false;
        await _joinDiscoveredRelay(relayAfterElectionDelay);
        return;
      }

      _initialDiscoveryPending = false;
      _connectionStatus = 'Aucun relais trouvé : création du relais…';
      notifyListeners();
      if (!_backgroundEnabled || _manualRelayStopped) return;
      await startRelay();
    } on SocketException catch (error) {
      _connectionStatus = 'Recherche du réseau local…';
      _lastError = 'Le relais local n’a pas pu démarrer : ${error.message}';
      notifyListeners();
    } on Object catch (error) {
      _connectionStatus = 'Recherche du réseau local…';
      _lastError = 'Connexion locale impossible : $error';
      notifyListeners();
    } finally {
      _automationInProgress = false;
    }
  }

  Future<_DiscoveredRelay?> _discoverRelay({
    required bool includeTcpScan,
  }) async {
    if (includeTcpScan) {
      final relay = await _discoverRelayByTcpScan();
      if (relay != null) return relay;
    }
    return _discoverRelayByBroadcast();
  }

  Future<_DiscoveredRelay?> _discoverRelayByTcpScan() async {
    if (configuredRelayPort < 1 || configuredRelayPort > 65535) return null;
    final addresses = await _localDiscoveryScanAddresses();
    const batchSize = 64;
    for (var start = 0; start < addresses.length; start += batchSize) {
      final end = min(start + batchSize, addresses.length);
      final results = await Future.wait(
        addresses.skip(start).take(end - start).map(_probeRelayAddress),
      );
      final relay = results.whereType<_DiscoveredRelay>().firstOrNull;
      if (relay != null) return relay;
    }
    return null;
  }

  Future<List<String>> _localDiscoveryScanAddresses() async {
    final configured = discoveryScanAddresses;
    if (configured != null) {
      return configured.toSet().toList()..sort();
    }

    final addresses = <String>{};
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    interfaces.sort((left, right) => left.name.compareTo(right.name));
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        final localOctets = address.rawAddress;
        if (localOctets.length != 4 ||
            !_isPrivateIpv4(address) ||
            localOctets[0] == 127) {
          continue;
        }

        final thirdOctets = <int>{localOctets[2]};
        final broadcastOctets = address.broadcast?.rawAddress;
        if (broadcastOctets != null &&
            broadcastOctets.length == 4 &&
            broadcastOctets[0] == localOctets[0] &&
            broadcastOctets[1] == localOctets[1] &&
            broadcastOctets[3] == 255 &&
            broadcastOctets[2] >= localOctets[2] &&
            broadcastOctets[2] - localOctets[2] <= 3) {
          thirdOctets.addAll(
            List<int>.generate(
              broadcastOctets[2] - localOctets[2] + 1,
              (index) => localOctets[2] + index,
            ),
          );
        }

        for (final thirdOctet in thirdOctets) {
          for (var hostOctet = 1; hostOctet < 255; hostOctet++) {
            addresses.add(
              '${localOctets[0]}.${localOctets[1]}.$thirdOctet.$hostOctet',
            );
            if (addresses.length >= _maxTcpScanAddresses) {
              return addresses.toList()..sort();
            }
          }
        }
      }
    }
    return addresses.toList()..sort();
  }

  Future<_DiscoveredRelay?> _probeRelayAddress(String host) async {
    final address = InternetAddress.tryParse(host);
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        !_isPrivateIpv4(address)) {
      return null;
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 250);
    try {
      final request = await client
          .getUrl(
            Uri(
              scheme: 'http',
              host: address.address,
              port: configuredRelayPort,
              path: '/health',
            ),
          )
          .timeout(const Duration(milliseconds: 350));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
        const Duration(milliseconds: 350),
      );
      if (response.statusCode != HttpStatus.ok) return null;
      final responseBody = await utf8.decoder
          .bind(response)
          .take(2049)
          .join()
          .timeout(const Duration(milliseconds: 350));
      if (responseBody.length > 2048) return null;
      final decoded = jsonDecode(responseBody);
      if (decoded is! Map<String, dynamic> ||
          decoded['service'] != protocolMarker ||
          decoded['protocol'] != protocolMarker ||
          decoded['type'] != 'relay') {
        return null;
      }
      final relayId = decoded['relay_id'];
      final port = decoded['port'];
      if (relayId is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(relayId) ||
          port is! int ||
          port != configuredRelayPort) {
        return null;
      }
      return _DiscoveredRelay(
        host: address.address,
        port: port,
        relayId: relayId,
      );
    } on SocketException {
      return null;
    } on TimeoutException {
      return null;
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<_DiscoveredRelay?> _discoverRelayByBroadcast() async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    final result = Completer<_DiscoveredRelay?>();
    final subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? datagram;
      while ((datagram = socket.receive()) != null) {
        try {
          final decoded = jsonDecode(utf8.decode(datagram!.data));
          if (decoded is! Map<String, dynamic> ||
              decoded['protocol'] != protocolMarker ||
              decoded['type'] != 'relay') {
            continue;
          }
          final relayId = decoded['relay_id'];
          final port = decoded['port'];
          if (relayId is String &&
              port is int &&
              _isPrivateIpv4(datagram.address) &&
              !result.isCompleted) {
            result.complete(
              _DiscoveredRelay(
                host: datagram.address.address,
                port: port,
                relayId: relayId,
              ),
            );
            break;
          }
        } on FormatException {
          continue;
        }
      }
    });
    _discoverySocket = socket;
    _discoverySubscription = subscription;
    final timeout = Timer(const Duration(seconds: 2), () {
      if (!result.isCompleted) result.complete(null);
    });
    try {
      final packet = utf8.encode(
        jsonEncode({'protocol': protocolMarker, 'type': 'discover'}),
      );
      final configuredTargets = discoveryBroadcastAddresses;
      final targets = configuredTargets == null
          ? <InternetAddress>{InternetAddress('255.255.255.255')}
          : configuredTargets.toSet();
      if (configuredTargets == null) {
        for (final interface in await NetworkInterface.list(
          includeLoopback: false,
          type: InternetAddressType.IPv4,
        )) {
          for (final address in interface.addresses) {
            final broadcast = address.broadcast;
            if (broadcast != null) targets.add(broadcast);
          }
        }
      }
      void sendDiscovery() {
        if (result.isCompleted) return;
        for (final target in targets) {
          socket.send(packet, target, discoveryPort);
        }
      }

      sendDiscovery();
      final resendTimer = Timer.periodic(
        const Duration(milliseconds: 350),
        (_) => sendDiscovery(),
      );
      try {
        return await result.future;
      } finally {
        resendTimer.cancel();
      }
    } finally {
      timeout.cancel();
      await subscription.cancel();
      socket.close();
      if (identical(_discoverySocket, socket)) {
        _discoverySocket = null;
        _discoverySubscription = null;
      }
    }
  }

  Future<void> _joinDiscoveredRelay(_DiscoveredRelay relay) async {
    final relayUri = Uri(scheme: 'http', host: relay.host, port: relay.port);
    final knownToken = await _secretStorage.read(
      '$_tokenPrefix${relay.relayId}',
    );
    if (knownToken != null) {
      await _saveRelayConnection(
        uri: relayUri,
        relayId: relay.relayId,
        token: knownToken,
      );
      await sync();
    } else {
      await requestApproval(host: relay.host, port: relay.port);
    }
  }

  Future<void> _startDiscoveryResponder() async {
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
    );
    _discoverySocket = socket;
    _discoverySubscription = socket.listen((event) {
      if (event != RawSocketEvent.read || !_isRelayHost) return;
      Datagram? datagram;
      while ((datagram = socket.receive()) != null) {
        try {
          final decoded = jsonDecode(utf8.decode(datagram!.data));
          if (decoded is! Map<String, dynamic> ||
              decoded['protocol'] != protocolMarker ||
              decoded['type'] != 'discover' ||
              !_isPrivateIpv4(datagram.address)) {
            continue;
          }
          socket.send(
            utf8.encode(
              jsonEncode({
                'protocol': protocolMarker,
                'type': 'relay',
                'relay_id': _relayInstanceId,
                'port': _server?.port,
              }),
            ),
            datagram.address,
            datagram.port,
          );
        } on FormatException {
          continue;
        }
      }
    });
  }

  Future<void> _saveRelayConnection({
    required Uri uri,
    required String? relayId,
    required String token,
  }) async {
    _relayUri = uri;
    _token = token;
    _pendingRelayId = null;
    _isRelayHost = false;
    await _preferences!.setString(_relayHostKey, uri.host);
    await _preferences!.setInt(_relayPortKey, uri.port);
    if (relayId != null) {
      await _secretStorage.write('$_tokenPrefix$relayId', token);
    }
    await _secretStorage.write('$_tokenPrefix${uri.host}:${uri.port}', token);
    await _preferences!.remove(_pendingRequestIdKey);
    _connectionStatus = 'Connecté au réseau local.';
    _lastError = null;
    notifyListeners();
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
    _pendingRelayId = null;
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
    _pendingRelayId = null;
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

  Future<void> _checkPendingApproval() async {
    final uri = _relayUri;
    final requestId = _preferences?.getString(_pendingRequestIdKey);
    final deviceId = _deviceId;
    if (uri == null || requestId == null || deviceId == null) {
      _relayUri = null;
      _pendingRelayId = null;
      _initialDiscoveryPending = true;
      return;
    }

    try {
      final response = await _request(
        uri,
        'POST',
        '/pair/status',
        body: {'request_id': requestId, 'device_id': deviceId},
      );
      final token = response['token'] as String?;
      if (token == null || token.isEmpty) {
        _connectionStatus = 'Autorisation demandée au poste relais.';
        notifyListeners();
        return;
      }
      await _saveRelayConnection(
        uri: uri,
        relayId: response['relay_id'] as String? ?? _pendingRelayId,
        token: token,
      );
      await sync();
    } on Object {
      _relayUri = null;
      _pendingRelayId = null;
      _initialDiscoveryPending = true;
      rethrow;
    }
  }

  Future<void> _sync() async {
    if (_isRelayHost) {
      _markOwnDeviceOnline();
      await _uploadPendingMessages();
      await _downloadMissingAudio();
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
      await _downloadMissingAudio();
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
    ChatReference? reference,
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
      reference: reference,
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
        if (message.hasAudio) await _uploadAudio(message);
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
        await _respond(request, HttpStatus.ok, {
          'service': protocolMarker,
          'protocol': protocolMarker,
          'type': 'relay',
          'relay_id': _relayInstanceId,
          'port': _server?.port,
        });
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/pair') {
        await _handlePair(request);
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/pair/request') {
        await _handlePairRequest(request);
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/pair/status') {
        await _handlePairStatus(request);
        return;
      }

      final userId = await _authenticatedUserId(request);
      if (userId == null) {
        await _respond(request, HttpStatus.unauthorized, {
          'error': 'Authentification du poste refusée.',
        });
        return;
      }

      final audioRoute = RegExp(r'^/audio/([A-Za-z0-9_-]+)$')
          .firstMatch(request.uri.path);
      if (audioRoute != null && request.method == 'PUT') {
        await _handleAudioUpload(request, userId, audioRoute.group(1)!);
        return;
      }
      if (audioRoute != null && request.method == 'GET') {
        await _handleAudioDownload(request, userId, audioRoute.group(1)!);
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
    _checkPairRateLimit(request);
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
    final token = _newSecret();
    final tokenHash = await _hashToken(token);
    _authorizedDevices.removeWhere((device) => device['device_id'] == deviceId);
    _authorizedDevices.add({
      'device_id': deviceId,
      'user_id': userId,
      'token_hash': tokenHash,
      'last_seen_at': null,
    });
    await _persist();
    await _respond(request, HttpStatus.ok, {'token': token});
  }

  Future<void> _handlePairRequest(HttpRequest request) async {
    _checkPairRateLimit(request);
    final body = await _readBody(request);
    final requestId = body['request_id'];
    final deviceId = body['device_id'];
    final userId = body['user_id'];
    final name = body['name'];
    final role = body['role'];
    if (body['protocol'] != protocolMarker ||
        requestId is! String ||
        requestId.isEmpty ||
        deviceId is! String ||
        deviceId.isEmpty ||
        userId is! int ||
        userId <= 0 ||
        name is! String ||
        name.trim().isEmpty ||
        role is! String ||
        role.trim().isEmpty) {
      throw const FormatException('Demande de connexion invalide.');
    }

    final authorized = _authorizedDevices.where(
      (device) => device['device_id'] == deviceId,
    );
    if (authorized.isNotEmpty) {
      final token = _newSecret();
      authorized.first['user_id'] = userId;
      authorized.first['token_hash'] = await _hashToken(token);
      authorized.first['last_seen_at'] = DateTime.now()
          .toUtc()
          .toIso8601String();
      _pendingPairings.remove(requestId);
      _issuedPairTokens.remove(requestId);
      _upsertParticipant(
        ChatIdentity(id: userId, name: name.trim(), role: role.trim()),
      );
      await _persist();
      await _respond(request, HttpStatus.ok, {
        'token': token,
        'relay_id': _relayInstanceId,
      });
      return;
    }

    _pendingPairings[requestId] = PendingChatDevice(
      requestId: requestId,
      deviceId: deviceId,
      userId: userId,
      name: name.trim(),
      role: role.trim(),
      requestedAt: DateTime.now(),
    );
    notifyListeners();
    await _respond(request, HttpStatus.accepted, {
      'pending': true,
      'relay_id': _relayInstanceId,
    });
  }

  Future<void> _handlePairStatus(HttpRequest request) async {
    final body = await _readBody(request);
    final requestId = body['request_id'];
    final deviceId = body['device_id'];
    if (requestId is! String || deviceId is! String) {
      throw const FormatException('Demande de connexion invalide.');
    }
    final token = _issuedPairTokens[requestId];
    if (token != null) {
      final pending = _pendingPairings[requestId];
      if (pending == null || pending.deviceId != deviceId) {
        throw _ChatRequestException(
          HttpStatus.forbidden,
          'Cette autorisation ne correspond pas à ce poste.',
        );
      }
      _pendingPairings.remove(requestId);
      _issuedPairTokens.remove(requestId);
      await _respond(request, HttpStatus.ok, {
        'token': token,
        'relay_id': _relayInstanceId,
      });
      notifyListeners();
      return;
    }
    final pending = _pendingPairings[requestId];
    if (pending == null || pending.deviceId != deviceId) {
      throw _ChatRequestException(
        HttpStatus.notFound,
        'La demande d’autorisation a expiré.',
      );
    }
    await _respond(request, HttpStatus.accepted, {'pending': true});
  }

  void _checkPairRateLimit(HttpRequest request) {
    final address = request.connectionInfo?.remoteAddress.address ?? '';
    final attempts = _pairAttempts.putIfAbsent(address, () => []);
    final cutoff = DateTime.now().subtract(const Duration(minutes: 1));
    attempts.removeWhere((attempt) => attempt.isBefore(cutoff));
    if (attempts.length >= 30) {
      throw _ChatRequestException(
        HttpStatus.tooManyRequests,
        'Trop de demandes. Réessayez dans une minute.',
      );
    }
    attempts.add(DateTime.now());
  }

  Future<int?> _authenticatedUserId(HttpRequest request) async {
    final token = request.headers.value('x-apc-chat-token');
    if (token == null || token.isEmpty) return null;
    final hash = await _hashToken(token);
    for (final device in _authorizedDevices) {
      if (device['token_hash'] == hash) {
        device['last_seen_at'] = DateTime.now().toUtc().toIso8601String();
        await _persist();
        return device['user_id'] as int;
      }
    }
    return null;
  }

  Future<void> _handleAudioUpload(
    HttpRequest request,
    int userId,
    String messageId,
  ) async {
    final message = _messages.where((item) => item.id == messageId).firstOrNull;
    if (message == null ||
        !message.hasAudio ||
        message.deleted ||
        message.senderId != userId) {
      throw const FormatException(
        'Ce message vocal ne peut pas recevoir de fichier.',
      );
    }

    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request) {
      if (bytes.length + chunk.length > _audioMaxBytes) {
        throw const FormatException(
          'Le message vocal dépasse la taille permise.',
        );
      }
      bytes.add(chunk);
    }
    if (bytes.length == 0) {
      throw const FormatException('Le fichier vocal est vide.');
    }
    final audioFile = _audioFile(messageId);
    await audioFile.parent.create(recursive: true);
    await audioFile.writeAsBytes(bytes.takeBytes(), flush: true);
    await _respond(request, HttpStatus.ok, {'success': true});
  }

  Future<void> _handleAudioDownload(
    HttpRequest request,
    int userId,
    String messageId,
  ) async {
    final message = _messages.where((item) => item.id == messageId).firstOrNull;
    if (message == null ||
        !message.hasAudio ||
        message.deleted ||
        !_conversations.any(
          (conversation) =>
              conversation.id == message.conversationId &&
              conversation.memberIds.contains(userId),
        )) {
      throw const FormatException('Message vocal introuvable.');
    }
    final file = _audioFile(messageId);
    if (!await file.exists()) {
      await _respond(request, HttpStatus.notFound, {
        'error': 'Le fichier vocal n’est pas encore arrivé au relais.',
      });
      return;
    }
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType('audio', 'mp4')
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..contentLength = await file.length();
    await request.response.addStream(file.openRead());
    await request.response.close();
  }

  Future<void> _downloadMissingAudio() async {
    for (final message in messages.where(
      (item) => item.hasAudio && !item.deleted,
    )) {
      if (!await _audioFile(message.id).exists()) {
        await _downloadAudio(message);
      }
    }
    for (final message in messages.where((item) => item.deleted)) {
      final file = _audioFile(message.id);
      if (await file.exists()) await file.delete();
    }
  }

  Future<bool> _downloadAudio(ChatMessage message) async {
    final uri = _relayUri;
    final token = _token;
    if (uri == null || token == null || _isRelayHost) return false;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.getUrl(uri.resolve('/audio/${message.id}'));
      request.headers.set('x-apc-chat-token', token);
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode == HttpStatus.notFound) return false;
      if (response.statusCode != HttpStatus.ok) {
        throw StateError(
          'Téléchargement vocal refusé (${response.statusCode}).',
        );
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > _audioMaxBytes) {
          throw const FormatException('Le fichier vocal dépasse 3 Mo.');
        }
        bytes.add(chunk);
      }
      if (bytes.length == 0) {
        throw const FormatException('Le fichier vocal téléchargé est vide.');
      }
      final file = _audioFile(message.id);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes.takeBytes(), flush: true);
      return true;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _uploadAudio(ChatMessage message) async {
    final uri = _relayUri;
    final token = _token;
    if (uri == null || token == null) return;
    final file = _audioFile(message.id);
    if (!await file.exists()) {
      throw StateError('Le fichier du message vocal est introuvable.');
    }
    final length = await file.length();
    if (length == 0 || length > _audioMaxBytes) {
      throw const FormatException('Le message vocal dépasse 3 Mo.');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.putUrl(uri.resolve('/audio/${message.id}'));
      request.headers
        ..set('x-apc-chat-token', token)
        ..contentLength = length
        ..contentType = ContentType('audio', 'mp4');
      await request.addStream(file.openRead());
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final responseBody = await utf8.decoder.bind(response).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final decoded = responseBody.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(responseBody) as Map<String, dynamic>;
        throw StateError(
          decoded['error'] as String? ??
              'Envoi vocal refusé (${response.statusCode}).',
        );
      }
    } finally {
      client.close(force: true);
    }
  }

  File _audioFile(String messageId) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(messageId)) {
      throw const FormatException('Identifiant vocal invalide.');
    }
    final directory = _audioDirectory;
    if (directory == null) {
      throw StateError('Le stockage des messages vocaux n’est pas prêt.');
    }
    return File('${directory.path}${Platform.pathSeparator}$messageId.m4a');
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
    final hasAudio = body['has_audio'] as bool? ?? false;
    final audioDurationMs = body['audio_duration_ms'] as int? ?? 0;
    final referenceJson = body['reference'];
    final reference = referenceJson is Map<String, dynamic>
        ? ChatReference.fromJson(referenceJson)
        : null;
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
    if ((!hasAudio && text.trim().isEmpty) ||
        text.length > 4000 ||
        hasAudio &&
            (audioDurationMs < 1 ||
                audioDurationMs > maxVoiceMessageDurationMs)) {
      throw const FormatException('Le contenu du message est invalide.');
    }
    final participant = _participants.firstWhere((item) => item.id == senderId);
    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: participant.name,
      text: text.trim(),
      createdAt: DateTime.now().toUtc(),
      hasAudio: hasAudio,
      audioDurationMs: audioDurationMs,
      reference: reference,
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
    final audioFile = _audioFile(messageId);
    if (await audioFile.exists()) await audioFile.delete();
    await _persist();
    notifyListeners();
  }

  Map<String, dynamic> _snapshotFor(int userId) {
    final conversations = _conversations
        .where((conversation) => conversation.memberIds.contains(userId))
        .toList();
    final conversationIds = conversations.map((item) => item.id).toSet();
    return {
      'participants': _participants
          .map(
            (item) => ChatParticipant(
              id: item.id,
              name: item.name,
              role: item.role,
              isOnline: _isParticipantOnline(item.id),
            ).toJson(),
          )
          .toList(),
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
      _token = _newSecret();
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
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  void _markOwnDeviceOnline() {
    final deviceId = _deviceId;
    if (deviceId == null) return;
    final device = _authorizedDevices.where(
      (item) => item['device_id'] == deviceId,
    );
    if (device.isNotEmpty) {
      device.first['last_seen_at'] = DateTime.now().toUtc().toIso8601String();
    }
    if (_identity != null) _upsertParticipant(_identity!);
  }

  bool _isParticipantOnline(int userId) {
    if (_isRelayHost && userId == _identity?.id) return true;
    final cutoff = DateTime.now().toUtc().subtract(_onlineWindow);
    return _authorizedDevices.any((device) {
      if (device['user_id'] != userId) return false;
      final lastSeen = DateTime.tryParse(
        device['last_seen_at'] as String? ?? '',
      );
      return lastSeen != null && !lastSeen.isBefore(cutoff);
    });
  }

  void _upsertParticipant(ChatIdentity identity) {
    final index = _participants.indexWhere((item) => item.id == identity.id);
    final participant = ChatParticipant(
      id: identity.id,
      name: identity.name,
      role: identity.role,
      isOnline:
          identity.id == _identity?.id || _isParticipantOnline(identity.id),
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

  String _newId() => _randomToken(16);

  String _newSecret() => _randomToken(32);

  String _randomToken(int length) {
    final random = Random.secure();
    return base64UrlEncode(
      List<int>.generate(length, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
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
    _automationTimer?.cancel();
    await _discoverySubscription?.cancel();
    _discoverySocket?.close();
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

class _DiscoveredRelay {
  const _DiscoveredRelay({
    required this.host,
    required this.port,
    required this.relayId,
  });

  final String host;
  final int port;
  final String relayId;
}
