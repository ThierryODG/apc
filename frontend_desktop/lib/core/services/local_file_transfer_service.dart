import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class TransferSecretStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _PlatformTransferSecretStorage implements TransferSecretStorage {
  _PlatformTransferSecretStorage() : _storage = const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class LocalFileTransferService {
  LocalFileTransferService({
    TransferSecretStorage? secretStorage,
    SharedPreferences? preferences,
    Future<Directory> Function()? supportDirectoryProvider,
  }) : _secretStorage = secretStorage ?? _PlatformTransferSecretStorage(),
       _providedPreferences = preferences,
       _appSupportDirectoryProvider = supportDirectoryProvider;

  static final LocalFileTransferService instance = LocalFileTransferService();
  static const _receiverPort = 45732;
  static const _discoveryAddress = '255.255.255.255';
  static const _receiverEnabledKey = 'file_transfer_receiver_enabled';
  static const _receiverDirectoryKey = 'file_transfer_receiver_directory';
  static const _deviceNameKey = 'file_transfer_device_name';
  static const _deviceIdKey = 'file_transfer_device_id';
  static const _pairedDevicesKey = 'file_transfer_paired_devices';
  static const _jobsKey = 'file_transfer_jobs';
  static const _receivedKey = 'file_transfer_received';
  static const _receiverSecretKey = 'apc_file_transfer_receiver_secret';
  static const _peerSecretKeyPrefix = 'apc_file_transfer_peer_';
  static const _chunkSize = 256 * 1024;
  static const _maxFrameSize = _chunkSize + 28;
  static const _pairPath = '/pair';
  static const _uploadPath = '/upload';

  final TransferSecretStorage _secretStorage;
  final SharedPreferences? _providedPreferences;
  final Future<Directory> Function()? _appSupportDirectoryProvider;
  final ValueNotifier<List<TransferPeer>> peers =
      ValueNotifier<List<TransferPeer>>([]);
  final ValueNotifier<List<TransferJob>> jobs =
      ValueNotifier<List<TransferJob>>([]);
  final ValueNotifier<List<ReceivedTransfer>> received =
      ValueNotifier<List<ReceivedTransfer>>([]);
  final ValueNotifier<String?> status = ValueNotifier<String?>(null);

  final Map<String, String> _secrets = {};
  final Set<String> _sendingPeers = {};
  HttpServer? _httpServer;
  RawDatagramSocket? _receiverSocket;
  final List<RawDatagramSocket> _clientSockets = [];
  Timer? _retryTimer;
  Timer? _discoveryTimer;
  SharedPreferences? _preferences;
  String _deviceId = '';
  String _deviceName = 'Poste APC';
  String? _receiverDirectory;
  bool _receiverEnabled = false;
  bool _initialized = false;
  int _discoveryRun = 0;

  bool get receiverEnabled => _receiverEnabled;
  String get deviceName => _deviceName;
  String? get receiverDirectory => _receiverDirectory;
  int? get receiverPort => _httpServer?.port;

  Future<void> initialize() async {
    if (_initialized) return;
    _preferences =
        _providedPreferences ?? await SharedPreferences.getInstance();
    _deviceId = _preferences!.getString(_deviceIdKey) ?? _newId();
    _deviceName = _preferences!.getString(_deviceNameKey) ?? 'Poste APC';
    _receiverDirectory = _preferences!.getString(_receiverDirectoryKey);
    _receiverEnabled = _preferences!.getBool(_receiverEnabledKey) ?? false;
    jobs.value = _decodeJobs(_preferences!.getStringList(_jobsKey) ?? const []);
    received.value = _decodeReceived(
      _preferences!.getStringList(_receivedKey) ?? const [],
    );
    _initialized = true;
    _retryTimer ??= Timer.periodic(
      const Duration(minutes: 5),
      (_) => _backgroundCycle(),
    );
    try {
      for (final peer in await pairedPeers()) {
        final secret = await _secretStorage.read(
          '$_peerSecretKeyPrefix${peer.deviceId}',
        );
        if (secret != null) _secrets[peer.deviceId] = secret;
      }
      await _preferences!.setString(_deviceIdKey, _deviceId);
      await _ensureClientSockets();
      if (_receiverEnabled) await _startReceiver();
      unawaited(_discoverReceiversSafely());
      if (jobs.value.any((job) => job.status == TransferJobStatus.queued)) {
        await _retryQueuedTransfers(discover: false);
      }
    } on SocketException catch (error) {
      status.value = _networkHelp(error.message);
    } on FileSystemException catch (error) {
      status.value =
          'Impossible d’initialiser les dossiers de réception : $error';
    } on PlatformException catch (error) {
      status.value =
          'Stockage sécurisé indisponible : ${error.message ?? error.code}';
      debugPrint('Stockage sécurisé APC indisponible : $error');
    }
  }

  Future<void> dispose() async {
    _retryTimer?.cancel();
    _retryTimer = null;
    _discoveryTimer?.cancel();
    _discoveryTimer = null;
    _discoveryRun++;
    await _stopReceiver();
    for (final socket in _clientSockets) {
      socket.close();
    }
    _clientSockets.clear();
    _initialized = false;
    _preferences = null;
  }

  Future<void> configureReceiver({
    required bool enabled,
    required String directory,
    required String name,
  }) async {
    _ensureInitialized();
    final trimmedDirectory = directory.trim();
    final trimmedName = name.trim();
    if (enabled && trimmedDirectory.isEmpty) {
      throw StateError('Choisissez un dossier de réception avant activation.');
    }
    if (trimmedName.isEmpty) {
      throw StateError('Le nom de ce poste ne peut pas être vide.');
    }

    if (enabled) {
      final directoryHandle = Directory(trimmedDirectory);
      if (!await directoryHandle.exists()) {
        await directoryHandle.create(recursive: true);
      }
      if (!await directoryHandle.exists()) {
        throw FileSystemException(
          'Le dossier de réception est introuvable.',
          trimmedDirectory,
        );
      }
    }

    _deviceName = trimmedName;
    _receiverDirectory = trimmedDirectory.isEmpty ? null : trimmedDirectory;
    _receiverEnabled = enabled;
    await _preferences!.setString(_deviceNameKey, _deviceName);
    await _preferences!.setString(
      _receiverDirectoryKey,
      _receiverDirectory ?? '',
    );
    await _preferences!.setBool(_receiverEnabledKey, enabled);

    if (enabled) {
      await _ensureDailyReceptionDirectory();
      await _ensureReceiverSecret();
      await _startReceiver();
      status.value = 'Réception active sur ce poste.';
    } else {
      await _stopReceiver();
      status.value = 'La réception locale est désactivée.';
    }
  }

  Future<String> receiverPairingCode() async {
    _ensureInitialized();
    if (!_receiverEnabled) {
      throw StateError('Activez d’abord la réception sur ce poste.');
    }
    return _ensureReceiverSecret();
  }

  Future<String> rotateReceiverPairingCode() async {
    _ensureInitialized();
    if (!_receiverEnabled) {
      throw StateError('Activez d’abord la réception sur ce poste.');
    }
    final code = _generatePairingCode();
    await _secretStorage.write(_receiverSecretKey, code);
    status.value =
        'Code renouvelé. Les postes déjà appairés doivent l’être à nouveau.';
    return code;
  }

  Future<void> discoverReceivers() async {
    _ensureInitialized();
    try {
      _discoveryTimer?.cancel();
      final discoveryRun = ++_discoveryRun;
      peers.value = [];
      final sockets = await _ensureClientSockets();
      final probe = utf8.encode(
        jsonEncode({'type': 'apc-discover-v1', 'device_id': _deviceId}),
      );
      var sent = 0;
      for (final socket in sockets) {
        socket.broadcastEnabled = true;
        sent += socket.send(
          probe,
          InternetAddress(_discoveryAddress),
          _receiverPort,
        );
      }
      if (sent == 0) {
        throw const SocketException(
          'Le signal de découverte n’a pas été envoyé.',
        );
      }
      status.value = 'Recherche des postes de réception sur le réseau local…';
      _discoveryTimer = Timer(const Duration(seconds: 3), () async {
        if (!_initialized ||
            discoveryRun != _discoveryRun ||
            peers.value.isNotEmpty) {
          return;
        }
        final paired = await pairedPeers();
        final names = paired.map((peer) => peer.name).join(', ');
        status.value = paired.isEmpty
            ? 'Aucun poste de réception détecté. Vérifiez que le poste est allumé, '
                  'que la réception est activée et que les deux appareils sont '
                  'sur le même Wi-Fi.'
            : 'Poste(s) appairé(s) non détecté(s) : $names. Vérifiez que le '
                  'récepteur est allumé et que les deux appareils sont sur le '
                  'même Wi-Fi.';
      });
    } on SocketException catch (error) {
      status.value = _networkHelp(error.message);
      rethrow;
    }
  }

  Future<TransferPeer?> discoverReceiverAt(String address) async {
    final target = InternetAddress.tryParse(address.trim());
    if (target == null || target.type != InternetAddressType.IPv4) {
      throw const FormatException(
        'Saisissez une adresse IPv4 valide pour le poste de réception.',
      );
    }

    _ensureInitialized();
    _discoveryTimer?.cancel();
    final discoveryRun = ++_discoveryRun;
    peers.value = [];
    final sockets = await _ensureClientSockets();
    final probe = utf8.encode(
      jsonEncode({'type': 'apc-discover-v1', 'device_id': _deviceId}),
    );
    var sent = 0;
    for (final socket in sockets) {
      sent += socket.send(probe, target, _receiverPort);
    }
    if (sent == 0) {
      throw SocketException(
        'La recherche n’a pas pu être envoyée à ${target.address}.',
      );
    }

    status.value = 'Recherche du poste ${target.address}…';
    final peer = await _waitForPeerAt(target.address, discoveryRun);
    if (peer == null && _initialized && discoveryRun == _discoveryRun) {
      status.value =
          'Aucun poste ne répond à ${target.address}. Vérifiez son adresse IP, '
          'que la réception est activée et que l’application reste ouverte.';
    }
    return peer;
  }

  Future<void> _discoverReceiversSafely() async {
    try {
      await discoverReceivers();
    } on SocketException catch (error) {
      status.value = _networkHelp(error.message);
    }
  }

  Future<List<TransferPeer>> pairedPeers() async {
    _ensureInitialized();
    final values = _preferences!.getStringList(_pairedDevicesKey) ?? const [];
    return values.map(_decodePeer).toList();
  }

  Future<void> pairReceiver(TransferPeer peer, String code) async {
    _ensureInitialized();
    final key = _decodePairingCode(code);
    final challenge = _randomBytes(32);
    final challengeText = base64UrlEncode(challenge);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(
        Uri(
          scheme: 'http',
          host: peer.address,
          port: peer.port,
          path: _pairPath,
        ),
      );
      request.persistentConnection = false;
      request.headers
        ..set('X-APC-Device', _deviceId)
        ..set('X-APC-Challenge', challengeText)
        ..set('X-APC-Auth', await _hmac(challenge, key));
      final response = await request.close();
      final responseBody = await utf8.decoder.bind(response).join();
      if (response.statusCode != HttpStatus.ok) {
        throw StateError(
          _responseMessage(responseBody, 'Le code d’appairage est refusé.'),
        );
      }
      final expected = await _hmac([
        ...challenge,
        ...utf8.encode(peer.deviceId),
      ], key);
      final actual = response.headers.value('x-apc-response');
      if (actual == null || !_constantTimeEquals(actual, expected)) {
        throw StateError('Le poste découvert n’a pas pu être authentifié.');
      }
    } finally {
      client.close(force: true);
    }

    _secrets[peer.deviceId] = base64UrlEncode(key);
    await _secretStorage.write(
      '$_peerSecretKeyPrefix${peer.deviceId}',
      _secrets[peer.deviceId]!,
    );
    final existing = await pairedPeers();
    final updated = [
      peer,
      ...existing.where((item) => item.deviceId != peer.deviceId),
    ];
    await _preferences!.setStringList(
      _pairedDevicesKey,
      updated.map((item) => jsonEncode(item.toJson())).toList(),
    );
    _rememberPeer(peer);
    status.value = 'Poste « ${peer.name} » appairé et authentifié.';
  }

  Future<void> unpairReceiver(String deviceId) async {
    _ensureInitialized();
    _secrets.remove(deviceId);
    await _secretStorage.delete('$_peerSecretKeyPrefix$deviceId');
    final stored = await pairedPeers();
    final remaining = stored
        .where((peer) => peer.deviceId != deviceId)
        .toList();
    await _preferences!.setStringList(
      _pairedDevicesKey,
      remaining.map((peer) => jsonEncode(peer.toJson())).toList(),
    );
    status.value = 'Appairage supprimé.';
  }

  Future<TransferJob> enqueueFile({
    required String path,
    required TransferPeer peer,
    required Map<String, dynamic> metadata,
  }) async {
    _ensureInitialized();
    final file = File(path);
    if (!await file.exists()) {
      throw FileSystemException('Le fichier source est introuvable.', path);
    }
    if (!_secrets.containsKey(peer.deviceId)) {
      throw StateError('Appairez le poste de réception avant l’envoi.');
    }
    final id = _newId();
    final supportDirectory =
        await (_appSupportDirectoryProvider?.call() ??
            _defaultAppSupportDirectory());
    final spoolDirectory = Directory(
      _joinPath([supportDirectory.path, 'file_transfers', 'outgoing']),
    );
    await spoolDirectory.create(recursive: true);
    final stagedPath = _joinPath([
      spoolDirectory.path,
      '${id}_${_safeSegment(_baseName(path))}',
    ]);
    await file.copy(stagedPath);
    final stagedFile = File(stagedPath);
    final stat = await stagedFile.stat();
    final job = TransferJob(
      id: id,
      path: stagedPath,
      peerId: peer.deviceId,
      peerName: peer.name,
      fileName: _baseName(path),
      size: stat.size,
      metadata: Map<String, dynamic>.from(metadata),
      createdAt: DateTime.now().toIso8601String(),
      status: TransferJobStatus.queued,
    );
    jobs.value = [...jobs.value, job];
    await _persistJobs();
    unawaited(_sendQueuedTransfers(peer.deviceId));
    return job;
  }

  Future<void> retryJob(String jobId) async {
    final index = jobs.value.indexWhere((job) => job.id == jobId);
    if (index < 0) throw StateError('Le transfert demandé est introuvable.');
    final job = jobs.value[index];
    if (job.status == TransferJobStatus.sent) return;
    _updateJob(job.copyWith(status: TransferJobStatus.queued, error: null));
    await _persistJobs();
    await discoverReceivers();
  }

  Future<String> _ensureReceiverSecret() async {
    final existing = await _secretStorage.read(_receiverSecretKey);
    if (existing != null && _decodePairingCode(existing).length == 32) {
      return existing;
    }
    final generated = _generatePairingCode();
    await _secretStorage.write(_receiverSecretKey, generated);
    return generated;
  }

  String _generatePairingCode() => base64UrlEncode(_randomBytes(32));

  Future<void> _startReceiver() async {
    if (_httpServer != null) return;
    final directory = _receiverDirectory;
    if (directory == null || directory.isEmpty) {
      throw StateError('Le dossier de réception n’est pas configuré.');
    }
    await _ensureDailyReceptionDirectory();
    await _ensureReceiverSecret();
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _receiverPort,
        reuseAddress: true,
      );
      _httpServer = server;
      _receiverSocket = socket;
      server.listen(
        _handleRequest,
        onError: (Object error, StackTrace stackTrace) {
          status.value = 'Erreur du récepteur local : $error';
          debugPrint('Erreur du récepteur APC : $error\n$stackTrace');
        },
      );
      socket.listen(_handleDiscoveryDatagrams);
    } on SocketException {
      await server.close(force: true);
      rethrow;
    }
  }

  Future<void> _ensureDailyReceptionDirectory() async {
    final root = _receiverDirectory;
    if (root == null || root.isEmpty) return;
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    await Directory(_joinPath([root, 'Impressions du jour - $date']))
        .create(recursive: true);
  }

  Future<void> _stopReceiver() async {
    final server = _httpServer;
    _httpServer = null;
    if (server != null) await server.close(force: true);
    _receiverSocket?.close();
    _receiverSocket = null;
  }

  Future<List<RawDatagramSocket>> _ensureClientSockets() async {
    if (_clientSockets.isNotEmpty) return _clientSockets;

    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    final addresses = <String, InternetAddress>{};
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        final bytes = address.rawAddress;
        if (address.type != InternetAddressType.IPv4 ||
            address.isLoopback ||
            (bytes[0] == 169 && bytes[1] == 254)) {
          continue;
        }
        addresses[address.address] = address;
      }
    }

    SocketException? lastError;
    for (final address in addresses.values) {
      try {
        final socket = await RawDatagramSocket.bind(address, 0);
        _clientSockets.add(socket);
        socket.listen(_handleClientDatagrams);
      } on SocketException catch (error) {
        lastError = error;
        debugPrint(
          'Impossible d’ouvrir le socket de découverte sur '
          '${address.address} : $error',
        );
      }
    }

    if (_clientSockets.isEmpty && lastError != null) throw lastError;
    if (_clientSockets.isEmpty) {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _clientSockets.add(socket);
      socket.listen(_handleClientDatagrams);
    }
    return _clientSockets;
  }

  void _handleDiscoveryDatagrams(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final socket = _receiverSocket;
    if (socket == null) return;
    Datagram? datagram;
    while ((datagram = socket.receive()) != null) {
      final packet = datagram!;
      try {
        final message = jsonDecode(utf8.decode(packet.data));
        if (message is! Map ||
            message['type'] != 'apc-discover-v1' ||
            message['device_id'] == _deviceId) {
          continue;
        }
        final response = utf8.encode(
          jsonEncode({
            'type': 'apc-receiver-v1',
            'device_id': _deviceId,
            'name': _deviceName,
            'port': _httpServer?.port,
          }),
        );
        socket.send(response, packet.address, packet.port);
      } on FormatException {
        continue;
      }
    }
  }

  void _handleClientDatagrams(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    for (final socket in _clientSockets) {
      Datagram? datagram;
      while ((datagram = socket.receive()) != null) {
        try {
          final message = jsonDecode(utf8.decode(datagram!.data));
          if (message is! Map ||
              message['type'] != 'apc-receiver-v1' ||
              message['device_id'] == _deviceId) {
            continue;
          }
          final port = int.tryParse(message['port']?.toString() ?? '');
          final id = message['device_id']?.toString() ?? '';
          if (port == null || port < 1 || port > 65535 || id.isEmpty) {
            continue;
          }
          final peer = TransferPeer(
            deviceId: id,
            name: message['name']?.toString() ?? 'Poste de réception',
            address: datagram.address.address,
            port: port,
          );
          _rememberPeer(peer);
        } on FormatException {
          continue;
        }
      }
    }
  }

  void _rememberPeer(TransferPeer peer) {
    final updated = [
      peer,
      ...peers.value.where((item) => item.deviceId != peer.deviceId),
    ];
    peers.value = updated;
    status.value = 'Poste découvert : ${peer.name}.';
    if (_secrets.containsKey(peer.deviceId)) {
      unawaited(_persistPairedPeerLocation(peer));
      unawaited(_sendQueuedTransfers(peer.deviceId));
    }
  }

  Future<TransferPeer?> _waitForPeerAt(
    String address,
    int discoveryRun, {
    String? deviceId,
  }) async {
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (_initialized &&
        discoveryRun == _discoveryRun &&
        DateTime.now().isBefore(deadline)) {
      final peer = peers.value
          .where(
            (peer) =>
                peer.address == address &&
                (deviceId == null || peer.deviceId == deviceId),
          )
          .firstOrNull;
      if (peer != null) return peer;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return peers.value
        .where(
          (peer) =>
              peer.address == address &&
              (deviceId == null || peer.deviceId == deviceId),
        )
        .firstOrNull;
  }

  Future<void> _persistPairedPeerLocation(TransferPeer peer) async {
    try {
      final paired = await pairedPeers();
      if (!paired.any((item) => item.deviceId == peer.deviceId)) return;
      final updated = [
        peer,
        ...paired.where((item) => item.deviceId != peer.deviceId),
      ];
      await _preferences!.setStringList(
        _pairedDevicesKey,
        updated.map((item) => jsonEncode(item.toJson())).toList(),
      );
    } on PlatformException catch (error) {
      status.value =
          'Impossible d’enregistrer l’adresse du poste : '
          '${error.message ?? error.code}';
      debugPrint('Mise à jour du poste appairé impossible : $error');
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (request.method == 'POST' && request.uri.path == _pairPath) {
      await _handlePairRequest(request);
      return;
    }
    if (request.method == 'POST' && request.uri.path == _uploadPath) {
      await _handleUploadRequest(request);
      return;
    }
    request.response
      ..statusCode = HttpStatus.notFound
      ..write('Route introuvable.')
      ..close();
  }

  Future<void> _handlePairRequest(HttpRequest request) async {
    try {
      final code = await _secretStorage.read(_receiverSecretKey);
      final challengeText = request.headers.value('x-apc-challenge');
      final auth = request.headers.value('x-apc-auth');
      final senderId = request.headers.value('x-apc-device') ?? '';
      if (code == null || challengeText == null || auth == null) {
        _respond(
          request,
          HttpStatus.unauthorized,
          'Requête d’appairage incomplète.',
        );
        return;
      }
      final key = _decodePairingCode(code);
      final challenge = base64Url.decode(base64Url.normalize(challengeText));
      final expected = await _hmac(challenge, key);
      if (!_constantTimeEquals(auth, expected)) {
        _respond(
          request,
          HttpStatus.unauthorized,
          'Code d’appairage invalide.',
        );
        return;
      }
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.set(
          'X-APC-Response',
          await _hmac([...challenge, ...utf8.encode(_deviceId)], key),
        )
        ..close();
      status.value = 'Un poste a été authentifié pour l’envoi local.';
      debugPrint('Appairage APC accepté depuis $senderId.');
    } on FormatException catch (error) {
      _respond(
        request,
        HttpStatus.badRequest,
        'Code d’appairage invalide : $error',
      );
    } on SocketException catch (error) {
      _respond(
        request,
        HttpStatus.serviceUnavailable,
        _networkHelp(error.message),
      );
    }
  }

  Future<void> _handleUploadRequest(HttpRequest request) async {
    File? partialFile;
    try {
      final code = await _secretStorage.read(_receiverSecretKey);
      final metadataHeader = request.headers.value('x-apc-metadata');
      if (code == null || metadataHeader == null) {
        _respond(
          request,
          HttpStatus.unauthorized,
          'Transfert non authentifié.',
        );
        return;
      }
      final metadataBox = base64Url.decode(base64Url.normalize(metadataHeader));
      final keyBytes = _decodePairingCode(code);
      final metadata = await _decryptMetadata(metadataBox, keyBytes);
      final transferId = metadata['transfer_id']?.toString();
      if (transferId == null ||
          !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(transferId)) {
        throw const FormatException('Identifiant de transfert manquant.');
      }
      final filename = _safeSegment(metadata['file_name']?.toString() ?? '');
      final receivedAt = DateTime.now();
      final orderNumber = _safeSegment(
        metadata['order_number']?.toString() ?? 'Commande',
      );
      final customer = _safeSegment(
        metadata['customer']?.toString() ?? 'Client',
      );
      final category = _safeSegment(
        metadata['category']?.toString() ?? 'Fichiers',
      );
      final root = _receiverDirectory;
      if (root == null || root.isEmpty) {
        _respond(
          request,
          HttpStatus.serviceUnavailable,
          'Dossier de réception non configuré.',
        );
        return;
      }
      final dateDirectory =
          '${receivedAt.year.toString().padLeft(4, '0')}-'
          '${receivedAt.month.toString().padLeft(2, '0')}-'
          '${receivedAt.day.toString().padLeft(2, '0')}';
      final directory = Directory(
        _joinPath([
          root,
          'Impressions du jour - $dateDirectory',
          customer,
          category,
        ]),
      );
      await directory.create(recursive: true);
      final basePrefix = _safeSegment(
        '${orderNumber}_${metadata['product'] ?? category}_'
        '${metadata['dimensions'] ?? ''}_${metadata['support'] ?? ''}',
      );
      final target = await _uniqueFile(
        directory.path,
        '${transferId}_${basePrefix}_$filename',
      );
      partialFile = File('${target.path}.part');
      final expectedSize = int.tryParse(metadata['size']?.toString() ?? '');
      if (expectedSize == null || expectedSize < 0) {
        _respond(request, HttpStatus.badRequest, 'Taille de fichier invalide.');
        return;
      }
      final output = await partialFile.open(mode: FileMode.write);
      var outputClosed = false;
      var receivedBytes = 0;
      var receivedChunks = 0;
      final reader = _ByteStreamReader(request);
      try {
        while (true) {
          final lengthBytes = await reader.readExact(4, allowEndOfStream: true);
          if (lengthBytes == null) break;
          final frameLength = ByteData.sublistView(lengthBytes).getUint32(0);
          if (frameLength < 28 || frameLength > _maxFrameSize) {
            throw const FormatException('Bloc de transfert invalide.');
          }
          final frame = await reader.readExact(frameLength);
          final nonce = frame!.sublist(0, 12);
          final mac = frame.sublist(12, 28);
          final ciphertext = frame.sublist(28);
          final cleartext = await _cipher.decrypt(
            SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
            secretKey: SecretKey(keyBytes),
            aad: utf8.encode('$transferId:$receivedChunks'),
          );
          receivedChunks++;
          receivedBytes += cleartext.length;
          if (receivedBytes > expectedSize) {
            throw const FormatException(
              'Le fichier reçu dépasse la taille annoncée.',
            );
          }
          await output.writeFrom(cleartext);
        }
        if (receivedBytes != expectedSize) {
          throw const FormatException('Le transfert est incomplet.');
        }
        await output.close();
        outputClosed = true;
        await partialFile.rename(target.path);
      } finally {
        await reader.close();
        if (!outputClosed) await output.close();
      }
      final receivedFile = ReceivedTransfer(
        id: _newId(),
        path: target.path,
        fileName: filename,
        orderNumber: orderNumber,
        customer: customer,
        category: category,
        receivedAt: receivedAt.toIso8601String(),
        size: receivedBytes,
      );
      received.value = [receivedFile, ...received.value];
      await _persistReceived();
      request.response
        ..statusCode = HttpStatus.created
        ..write(
          jsonEncode({
            'message': 'Fichier reçu.',
            'file': target.uri.pathSegments.last,
          }),
        )
        ..close();
      status.value = 'Fichier reçu : ${receivedFile.fileName}.';
    } on FormatException catch (error) {
      await _removePartialFile(partialFile);
      _respond(request, HttpStatus.badRequest, error.message);
    } on FileSystemException catch (error) {
      await _removePartialFile(partialFile);
      _respond(request, HttpStatus.insufficientStorage, error.message);
      status.value = 'Écriture du fichier reçue impossible : $error';
    } on SecretBoxAuthenticationError {
      await _removePartialFile(partialFile);
      _respond(
        request,
        HttpStatus.unauthorized,
        'Le fichier ne peut pas être authentifié.',
      );
    } on SocketException catch (error) {
      await _removePartialFile(partialFile);
      _respond(request, HttpStatus.badRequest, _networkHelp(error.message));
    } on HttpException catch (error) {
      await _removePartialFile(partialFile);
      _respond(
        request,
        HttpStatus.badRequest,
        'Connexion interrompue : ${error.message}',
      );
      status.value = 'Un envoi a été interrompu avant sa fin.';
    }
  }

  Future<void> _removePartialFile(File? file) async {
    if (file == null) return;
    try {
      await file.delete();
    } on FileSystemException catch (error) {
      if (error.osError?.errorCode == 2) return;
      status.value =
          'Impossible de supprimer un fichier de transfert incomplet : $error';
      debugPrint('Nettoyage de fichier APC incomplet impossible : $error');
    }
  }

  Future<SecretBox> _encryptMetadata(
    Map<String, dynamic> metadata,
    List<int> key,
  ) {
    return _cipher.encrypt(
      utf8.encode(jsonEncode(metadata)),
      secretKey: SecretKey(key),
    );
  }

  Future<Map<String, dynamic>> _decryptMetadata(
    List<int> packed,
    List<int> key,
  ) async {
    if (packed.length < 28) {
      throw const FormatException('Métadonnées de transfert incomplètes.');
    }
    final clear = await _cipher.decrypt(
      SecretBox(
        packed.sublist(28),
        nonce: packed.sublist(0, 12),
        mac: Mac(packed.sublist(12, 28)),
      ),
      secretKey: SecretKey(key),
    );
    final decoded = jsonDecode(utf8.decode(clear));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Métadonnées de transfert invalides.');
    }
    return decoded;
  }

  Future<void> _sendQueuedTransfers(String peerId) async {
    if (!_sendingPeers.add(peerId)) return;
    try {
      final encodedKey = _secrets[peerId];
      if (encodedKey == null) {
        await _setQueuedPeerError(
          peerId,
          'L’appairage local est manquant. Appairez à nouveau ce poste.',
          failed: true,
        );
        return;
      }

      var peer = peers.value
          .where((item) => item.deviceId == peerId)
          .firstOrNull;
      if (peer == null) {
        await discoverReceivers();
        peer = await _waitForDiscoveredPeer(peerId);
      }
      if (peer == null) {
        final savedPeer = (await pairedPeers())
            .where((item) => item.deviceId == peerId)
            .firstOrNull;
        if (savedPeer != null) {
          peer = await discoverReceiverAt(savedPeer.address);
          if (peer?.deviceId != peerId) peer = null;
        }
      }
      if (peer == null) {
        await _setQueuedPeerError(
          peerId,
          'Le poste appairé est introuvable. Vérifiez qu’il est allumé, '
          'connecté au réseau et que la réception est activée.',
        );
        return;
      }

      final key = _decodePairingCode(encodedKey);
      final attemptedJobs = <String>{};
      while (true) {
        final job = jobs.value
            .where(
              (item) =>
                  item.peerId == peerId &&
                  item.status == TransferJobStatus.queued &&
                  !attemptedJobs.contains(item.id),
            )
            .firstOrNull;
        if (job == null) break;
        attemptedJobs.add(job.id);
        await _sendJob(job, peer, key);
      }
    } on FormatException catch (error) {
      for (final job in jobs.value.where(
        (item) =>
            item.peerId == peerId && item.status == TransferJobStatus.queued,
      )) {
        _updateJob(
          job.copyWith(
            status: TransferJobStatus.failed,
            error:
                'La clé d’appairage enregistrée est invalide : ${error.message}',
          ),
        );
      }
      status.value = 'La clé d’appairage de ce poste est invalide.';
      await _persistJobs();
    } on SocketException catch (error) {
      await _setQueuedPeerError(peerId, _networkHelp(error.message));
    } on PlatformException catch (error) {
      status.value =
          'Accès au stockage sécurisé impossible : ${error.message ?? error.code}';
      debugPrint('Stockage sécurisé APC indisponible : $error');
    } finally {
      _sendingPeers.remove(peerId);
    }
  }

  Future<TransferPeer?> _waitForDiscoveredPeer(String deviceId) async {
    final discoveryRun = _discoveryRun;
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (_initialized &&
        discoveryRun == _discoveryRun &&
        DateTime.now().isBefore(deadline)) {
      final peer = peers.value
          .where((peer) => peer.deviceId == deviceId)
          .firstOrNull;
      if (peer != null) return peer;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return peers.value.where((peer) => peer.deviceId == deviceId).firstOrNull;
  }

  Future<void> _setQueuedPeerError(
    String peerId,
    String message, {
    bool failed = false,
  }) async {
    for (final job in jobs.value.where(
      (item) =>
          item.peerId == peerId && item.status == TransferJobStatus.queued,
    )) {
      _updateJob(
        job.copyWith(
          status: failed ? TransferJobStatus.failed : TransferJobStatus.queued,
          error: message,
        ),
      );
    }
    status.value = message;
    await _persistJobs();
  }

  Future<void> _sendJob(
    TransferJob job,
    TransferPeer peer,
    List<int> key,
  ) async {
    final source = File(job.path);
    if (!await source.exists()) {
      _updateJob(
        job.copyWith(
          status: TransferJobStatus.failed,
          error: 'Le fichier source a été déplacé ou supprimé.',
        ),
      );
      await _persistJobs();
      return;
    }
    final current = job.copyWith(
      status: TransferJobStatus.sending,
      progress: 0,
      error: null,
    );
    _updateJob(current);
    await _persistJobs();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(minutes: 5);
    try {
      final metadata = {
        ...job.metadata,
        'file_name': job.fileName,
        'size': job.size,
        'transfer_id': job.id,
      };
      final encryptedMetadata = await _encryptMetadata(metadata, key);
      final request = await client.postUrl(
        Uri(
          scheme: 'http',
          host: peer.address,
          port: peer.port,
          path: _uploadPath,
        ),
      );
      request.headers
        ..set(HttpHeaders.contentTypeHeader, 'application/octet-stream')
        ..set(
          'X-APC-Metadata',
          base64UrlEncode([
            ...encryptedMetadata.nonce,
            ...encryptedMetadata.mac.bytes,
            ...encryptedMetadata.cipherText,
          ]),
        );
      await request.addStream(_encryptedFileStream(source, key, current));
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      if (response.statusCode != HttpStatus.created) {
        throw StateError(
          _responseMessage(body, 'Le poste a refusé le fichier.'),
        );
      }
      _updateJob(current.copyWith(status: TransferJobStatus.sent, progress: 1));
      status.value = 'Fichier transféré vers ${peer.name} : ${job.fileName}.';
      try {
        await source.delete();
      } on FileSystemException catch (error) {
        status.value =
            'Fichier transmis, mais le nettoyage du fichier temporaire a échoué : ${error.message}';
      }
    } on SocketException catch (error) {
      _updateJob(
        current.copyWith(
          status: TransferJobStatus.queued,
          error: _networkHelp(error.message),
        ),
      );
      status.value = _networkHelp(error.message);
    } on HttpException catch (error) {
      _updateJob(
        current.copyWith(
          status: TransferJobStatus.queued,
          error: 'Connexion interrompue : ${error.message}',
        ),
      );
    } on TimeoutException catch (error) {
      _updateJob(
        current.copyWith(
          status: TransferJobStatus.queued,
          error: 'Le poste de réception ne répond pas : $error',
        ),
      );
    } on FileSystemException catch (error) {
      _updateJob(
        current.copyWith(
          status: TransferJobStatus.failed,
          error: 'Lecture du fichier impossible : ${error.message}',
        ),
      );
    } on StateError catch (error) {
      _updateJob(
        current.copyWith(
          status: TransferJobStatus.failed,
          error: error.message,
        ),
      );
    } on FormatException catch (error) {
      _updateJob(
        current.copyWith(
          status: TransferJobStatus.failed,
          error: error.message,
        ),
      );
    } finally {
      client.close(force: true);
      await _persistJobs();
    }
  }

  Stream<List<int>> _encryptedFileStream(
    File file,
    List<int> key,
    TransferJob job,
  ) async* {
    var sentBytes = 0;
    var chunkIndex = 0;
    var lastProgressUpdate = DateTime.fromMillisecondsSinceEpoch(0);
    await for (final input in file.openRead()) {
      for (var start = 0; start < input.length; start += _chunkSize) {
        final end = min(start + _chunkSize, input.length);
        final cleartext = input.sublist(start, end);
        final encrypted = await _cipher.encrypt(
          cleartext,
          secretKey: SecretKey(key),
          aad: utf8.encode('${job.id}:$chunkIndex'),
        );
        final record = [
          ...encrypted.nonce,
          ...encrypted.mac.bytes,
          ...encrypted.cipherText,
        ];
        final frameHeader = ByteData(4)..setUint32(0, record.length);
        yield [...frameHeader.buffer.asUint8List(), ...record];
        sentBytes += cleartext.length;
        chunkIndex++;
        final now = DateTime.now();
        if (now.difference(lastProgressUpdate).inMilliseconds >= 250 ||
            sentBytes == job.size) {
          _updateJob(
            job.copyWith(progress: job.size == 0 ? 1 : sentBytes / job.size),
          );
          lastProgressUpdate = now;
        }
      }
    }
    if (sentBytes != job.size) {
      throw FileSystemException(
        'Le fichier source a changé pendant le transfert.',
        file.path,
      );
    }
  }

  Future<void> _retryQueuedTransfers({bool discover = true}) async {
    if (!_initialized) return;
    final queued = jobs.value.where(
      (job) => job.status == TransferJobStatus.queued,
    );
    if (queued.isEmpty) return;
    try {
      if (discover) await discoverReceivers();
      for (final peerId in queued.map((job) => job.peerId).toSet()) {
        await _sendQueuedTransfers(peerId);
      }
    } on SocketException catch (error) {
      status.value = _networkHelp(error.message);
    }
  }

  Future<void> _backgroundCycle() async {
    if (!_initialized) return;
    try {
      if (_receiverEnabled) {
        await _ensureDailyReceptionDirectory();
        if (_httpServer == null) await _startReceiver();
      }
      await discoverReceivers();
      await _retryQueuedTransfers(discover: false);
    } on SocketException catch (error) {
      status.value = _networkHelp(error.message);
    } on PlatformException catch (error) {
      status.value =
          'Stockage sécurisé indisponible : ${error.message ?? error.code}';
      debugPrint('Stockage sécurisé APC indisponible : $error');
    }
  }

  Future<void> _persistJobs() async {
    await _preferences!.setStringList(
      _jobsKey,
      jobs.value.map((job) => jsonEncode(job.toJson())).toList(),
    );
  }

  Future<void> _persistReceived() async {
    await _preferences!.setStringList(
      _receivedKey,
      received.value.map((file) => jsonEncode(file.toJson())).toList(),
    );
  }

  void _updateJob(TransferJob updated) {
    jobs.value = jobs.value
        .map((job) => job.id == updated.id ? updated : job)
        .toList();
  }

  void _respond(HttpRequest request, int code, String message) {
    request.response
      ..statusCode = code
      ..headers.contentType = ContentType.text
      ..write(message)
      ..close();
  }

  Future<File> _uniqueFile(String directory, String name) async {
    final separator = Platform.pathSeparator;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final extension = dot > 0 ? name.substring(dot) : '';
    var candidate = File('$directory$separator$name');
    var suffix = 1;
    while (await candidate.exists()) {
      candidate = File('$directory$separator$stem ($suffix)$extension');
      suffix++;
    }
    return candidate;
  }

  static String safeFileSegment(String value) => _safeSegment(value);

  static String _safeSegment(String value) {
    final cleaned = value
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'[. ]+$'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') return 'Sans nom';
    final reserved = RegExp(
      r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\..*)?$',
      caseSensitive: false,
    );
    final safe = reserved.hasMatch(cleaned) ? '_$cleaned' : cleaned;
    return safe.length > 100 ? safe.substring(0, 100).trim() : safe;
  }

  static String _baseName(String path) {
    final separator = max(path.lastIndexOf('/'), path.lastIndexOf(r'\'));
    return path.substring(separator + 1);
  }

  static String _joinPath(List<String> segments) {
    var result = segments.first;
    for (final segment in segments.skip(1)) {
      if (!result.endsWith(Platform.pathSeparator)) {
        result += Platform.pathSeparator;
      }
      result += segment;
    }
    return result;
  }

  static Future<Directory> _defaultAppSupportDirectory() async {
    final String? baseDirectory;
    if (Platform.isWindows) {
      baseDirectory = Platform.environment['LOCALAPPDATA'];
    } else if (Platform.isMacOS) {
      final home = Platform.environment['HOME'];
      baseDirectory = home == null
          ? null
          : _joinPath([home, 'Library', 'Application Support']);
    } else if (Platform.isLinux) {
      baseDirectory =
          Platform.environment['XDG_DATA_HOME'] ??
          (Platform.environment['HOME'] == null
              ? null
              : _joinPath([Platform.environment['HOME']!, '.local', 'share']));
    } else {
      throw UnsupportedError(
        'Le transfert local est disponible sur Windows, macOS et Linux.',
      );
    }
    if (baseDirectory == null || baseDirectory.trim().isEmpty) {
      throw StateError('Le dossier local de l’application est introuvable.');
    }
    return Directory(_joinPath([baseDirectory, 'Africa Print Communication']));
  }

  static String _newId() {
    final bytes = _randomBytes(16);
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static List<int> _decodePairingCode(String code) {
    final decoded = base64Url.decode(base64Url.normalize(code.trim()));
    if (decoded.length != 32) {
      throw const FormatException('Le code doit contenir une clé de 256 bits.');
    }
    return decoded;
  }

  static final _cipher = AesGcm.with256bits();

  static Future<String> _hmac(List<int> message, List<int> key) async {
    final mac = await Hmac.sha256().calculateMac(
      message,
      secretKey: SecretKey(key),
    );
    return base64UrlEncode(mac.bytes);
  }

  static bool _constantTimeEquals(String first, String second) {
    final left = utf8.encode(first);
    final right = utf8.encode(second);
    if (left.length != right.length) return false;
    var difference = 0;
    for (var index = 0; index < left.length; index++) {
      difference |= left[index] ^ right[index];
    }
    return difference == 0;
  }

  static String _responseMessage(String body, String fallback) {
    final trimmed = body.trim();
    return trimmed.isEmpty ? fallback : trimmed;
  }

  static String _networkHelp(String reason) =>
      'Connexion au réseau local impossible ($reason). Vérifiez que les postes '
      'sont sur le même Wi-Fi, que l’isolation des clients est désactivée et '
      'qu’Africa Print Communication est autorisé sur le réseau privé du '
      'Pare-feu Windows.';

  void _ensureInitialized() {
    if (!_initialized || _preferences == null) {
      throw StateError('Le service de transfert local n’est pas initialisé.');
    }
  }

  TransferPeer _decodePeer(String value) {
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Poste appairé invalide.');
    }
    return TransferPeer.fromJson(decoded);
  }

  List<TransferJob> _decodeJobs(List<String> values) => values
      .map((value) => TransferJob.fromJson(jsonDecode(value)))
      .map(
        (job) => job.status == TransferJobStatus.sending
            ? job.copyWith(status: TransferJobStatus.queued)
            : job,
      )
      .toList();

  List<ReceivedTransfer> _decodeReceived(List<String> values) => values
      .map((value) => ReceivedTransfer.fromJson(jsonDecode(value)))
      .toList();
}

class TransferPeer {
  const TransferPeer({
    required this.deviceId,
    required this.name,
    required this.address,
    required this.port,
  });

  final String deviceId;
  final String name;
  final String address;
  final int port;

  Map<String, dynamic> toJson() => {
    'device_id': deviceId,
    'name': name,
    'address': address,
    'port': port,
  };

  factory TransferPeer.fromJson(Map<String, dynamic> json) => TransferPeer(
    deviceId: json['device_id']?.toString() ?? '',
    name: json['name']?.toString() ?? 'Poste APC',
    address: json['address']?.toString() ?? '',
    port: int.tryParse(json['port']?.toString() ?? '') ?? 0,
  );
}

enum TransferJobStatus { queued, sending, sent, failed }

class TransferJob {
  const TransferJob({
    required this.id,
    required this.path,
    required this.peerId,
    required this.peerName,
    required this.fileName,
    required this.size,
    required this.metadata,
    required this.createdAt,
    required this.status,
    this.progress = 0,
    this.error,
  });

  final String id;
  final String path;
  final String peerId;
  final String peerName;
  final String fileName;
  final int size;
  final Map<String, dynamic> metadata;
  final String createdAt;
  final TransferJobStatus status;
  final double progress;
  final String? error;

  TransferJob copyWith({
    TransferJobStatus? status,
    double? progress,
    String? error,
  }) => TransferJob(
    id: id,
    path: path,
    peerId: peerId,
    peerName: peerName,
    fileName: fileName,
    size: size,
    metadata: metadata,
    createdAt: createdAt,
    status: status ?? this.status,
    progress: progress ?? this.progress,
    error: error,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'peer_id': peerId,
    'peer_name': peerName,
    'file_name': fileName,
    'size': size,
    'metadata': metadata,
    'created_at': createdAt,
    'status': status.name,
    'progress': progress,
    'error': error,
  };

  factory TransferJob.fromJson(Map<String, dynamic> json) => TransferJob(
    id: json['id']?.toString() ?? '',
    path: json['path']?.toString() ?? '',
    peerId: json['peer_id']?.toString() ?? '',
    peerName: json['peer_name']?.toString() ?? '',
    fileName: json['file_name']?.toString() ?? '',
    size: int.tryParse(json['size']?.toString() ?? '') ?? 0,
    metadata: json['metadata'] is Map
        ? Map<String, dynamic>.from(json['metadata'] as Map)
        : const {},
    createdAt: json['created_at']?.toString() ?? '',
    status: TransferJobStatus.values.firstWhere(
      (item) => item.name == json['status'],
      orElse: () => TransferJobStatus.queued,
    ),
    progress: double.tryParse(json['progress']?.toString() ?? '') ?? 0,
    error: json['error']?.toString(),
  );
}

class ReceivedTransfer {
  const ReceivedTransfer({
    required this.id,
    required this.path,
    required this.fileName,
    required this.orderNumber,
    required this.customer,
    required this.category,
    required this.receivedAt,
    required this.size,
  });

  final String id;
  final String path;
  final String fileName;
  final String orderNumber;
  final String customer;
  final String category;
  final String receivedAt;
  final int size;

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'file_name': fileName,
    'order_number': orderNumber,
    'customer': customer,
    'category': category,
    'received_at': receivedAt,
    'size': size,
  };

  factory ReceivedTransfer.fromJson(Map<String, dynamic> json) =>
      ReceivedTransfer(
        id: json['id']?.toString() ?? '',
        path: json['path']?.toString() ?? '',
        fileName: json['file_name']?.toString() ?? '',
        orderNumber: json['order_number']?.toString() ?? '',
        customer: json['customer']?.toString() ?? '',
        category: json['category']?.toString() ?? '',
        receivedAt: json['received_at']?.toString() ?? '',
        size: int.tryParse(json['size']?.toString() ?? '') ?? 0,
      );
}

class _ByteStreamReader {
  _ByteStreamReader(Stream<List<int>> stream)
    : _iterator = StreamIterator(stream);

  final StreamIterator<List<int>> _iterator;
  List<int> _buffer = [];
  int _offset = 0;

  Future<Uint8List?> readExact(
    int length, {
    bool allowEndOfStream = false,
  }) async {
    while (_buffer.length - _offset < length) {
      if (!await _iterator.moveNext()) {
        if (allowEndOfStream && _buffer.length == _offset) return null;
        throw const FormatException(
          'Le transfert s’est terminé au milieu d’un bloc.',
        );
      }
      if (_offset > 0) {
        _buffer = _buffer.sublist(_offset);
        _offset = 0;
      }
      _buffer.addAll(_iterator.current);
    }
    final end = _offset + length;
    final result = Uint8List.fromList(_buffer.sublist(_offset, end));
    _offset = end;
    if (_offset == _buffer.length) {
      _buffer = [];
      _offset = 0;
    }
    return result;
  }

  Future<void> close() async {
    while (await _iterator.moveNext()) {}
    await _iterator.cancel();
  }
}
