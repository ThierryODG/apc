import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/features/communications/data/local_communications_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryChatSecretStorage implements ChatSecretStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

Future<int> _unusedUdpPort() async {
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  final port = socket.port;
  socket.close();
  return port;
}

Future<InternetAddress> _firstPrivateIpv4Address() async {
  for (final interface in await NetworkInterface.list(
    includeLoopback: false,
    type: InternetAddressType.IPv4,
  )) {
    for (final address in interface.addresses) {
      final bytes = address.rawAddress;
      final isPrivate =
          bytes[0] == 10 ||
          (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
          (bytes[0] == 192 && bytes[1] == 168);
      if (isPrivate) return address;
    }
  }
  throw StateError('Aucune interface IPv4 privée disponible pour ce test.');
}

void main() {
  late SharedPreferences preferences;
  late Directory hostDirectory;
  late Directory clientDirectory;
  late Directory thirdDirectory;
  late Directory fourthDirectory;
  late _MemoryChatSecretStorage secretStorage;
  LocalCommunicationsService? host;
  LocalCommunicationsService? client;
  LocalCommunicationsService? third;
  LocalCommunicationsService? fourth;
  LocalCommunicationsService? restoredHost;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    hostDirectory = await Directory.systemTemp.createTemp('apc-chat-host-');
    clientDirectory = await Directory.systemTemp.createTemp('apc-chat-client-');
    thirdDirectory = await Directory.systemTemp.createTemp('apc-chat-third-');
    fourthDirectory = await Directory.systemTemp.createTemp('apc-chat-fourth-');
    secretStorage = _MemoryChatSecretStorage();
    host = null;
    client = null;
    third = null;
    fourth = null;
    restoredHost = null;
  });

  test(
    'automatic connection discovers an existing relay before hosting',
    () async {
      final discoveryPort = await _unusedUdpPort();
      await preferences.setString('apc_local_chat_device_id', 'relay-device');
      host = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => hostDirectory,
        configuredRelayPort: 0,
        discoveryPort: discoveryPort,
      );
      await host!.initialize(
        const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
      );
      await host!.startRelay();

      await preferences.setString('apc_local_chat_device_id', 'client-device');
      client = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => clientDirectory,
        configuredRelayPort: 0,
        discoveryPort: discoveryPort,
        discoveryBroadcastAddresses: [InternetAddress.loopbackIPv4],
      );
      await client!.initialize(
        const ChatIdentity(id: 2, name: 'Atelier', role: 'production'),
      );

      expect(client!.sessionActivated, isFalse);
      await client!.startAutomaticConnection();

      expect(client!.sessionActivated, isTrue);
      expect(client!.isRelayHost, isFalse);
      expect(client!.connectionStatus, contains('Autorisation demandée'));
      expect(host!.pendingDevices.single.userId, 2);
    },
  );

  test(
    'automatic connection discovers and verifies relay by TCP address scan',
    () async {
      final discoveryPort = await _unusedUdpPort();
      await preferences.setString('apc_local_chat_device_id', 'relay-device');
      host = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => hostDirectory,
        configuredRelayPort: 0,
        discoveryPort: discoveryPort,
      );
      await host!.initialize(
        const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
      );
      await host!.startRelay();

      await preferences.setString('apc_local_chat_device_id', 'client-device');
      client = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => clientDirectory,
        configuredRelayPort: host!.relayPort!,
        discoveryPort: discoveryPort,
        discoveryBroadcastAddresses: const [],
        discoveryScanAddresses: const ['127.0.0.1'],
      );
      await client!.initialize(
        const ChatIdentity(id: 2, name: 'Atelier', role: 'production'),
      );

      await client!.startAutomaticConnection();

      expect(client!.isRelayHost, isFalse);
      expect(client!.connectionStatus, contains('Autorisation demandée'));
      expect(host!.pendingDevices.single.userId, 2);
    },
  );

  test(
    'automatic TCP scan includes the active private network interface',
    () async {
      final discoveryPort = await _unusedUdpPort();
      await _firstPrivateIpv4Address();
      await preferences.setString('apc_local_chat_device_id', 'relay-device');
      host = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => hostDirectory,
        configuredRelayPort: 0,
        discoveryPort: discoveryPort,
      );
      await host!.initialize(
        const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
      );
      await host!.startRelay();

      await preferences.setString('apc_local_chat_device_id', 'client-device');
      client = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => clientDirectory,
        configuredRelayPort: host!.relayPort!,
        discoveryPort: discoveryPort,
        discoveryBroadcastAddresses: const [],
      );
      await client!.initialize(
        const ChatIdentity(id: 2, name: 'Atelier', role: 'production'),
      );

      await client!.startAutomaticConnection();

      expect(client!.isRelayHost, isFalse);
      expect(client!.connectionStatus, contains('Autorisation demandée'));
      expect(host!.pendingDevices.single.userId, 2);
    },
  );

  test('automatic discovery retries while a relay is starting', () async {
    final discoveryPort = await _unusedUdpPort();
    await preferences.setString('apc_local_chat_device_id', 'relay-device');
    host = LocalCommunicationsService(
      secretStorage: secretStorage,
      preferences: preferences,
      directoryProvider: () async => hostDirectory,
      configuredRelayPort: 0,
      discoveryPort: discoveryPort,
    );
    await host!.initialize(
      const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
    );

    await preferences.setString('apc_local_chat_device_id', 'client-device');
    client = LocalCommunicationsService(
      secretStorage: secretStorage,
      preferences: preferences,
      directoryProvider: () async => clientDirectory,
      configuredRelayPort: 0,
      discoveryPort: discoveryPort,
      discoveryBroadcastAddresses: [InternetAddress.loopbackIPv4],
    );
    await client!.initialize(
      const ChatIdentity(id: 2, name: 'Atelier', role: 'production'),
    );

    final relayStartup = () async {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await host!.startRelay();
    }();
    final connection = client!.startAutomaticConnection();
    await relayStartup;
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(host!.pendingDevices.single.userId, 2);
    await connection;
    expect(client!.isRelayHost, isFalse);
  });

  test(
    'automatic connection starts a relay only after discovery finds none',
    () async {
      final discoveryPort = await _unusedUdpPort();
      client = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => clientDirectory,
        configuredRelayPort: 0,
        discoveryPort: discoveryPort,
        discoveryBroadcastAddresses: [InternetAddress.loopbackIPv4],
      );
      await client!.initialize(
        const ChatIdentity(id: 2, name: 'Atelier', role: 'production'),
      );

      expect(client!.sessionActivated, isFalse);
      expect(client!.isRelayHost, isFalse);
      await client!.startAutomaticConnection();

      expect(client!.sessionActivated, isTrue);
      expect(client!.isRelayHost, isTrue);
    },
  );

  tearDown(() async {
    await restoredHost?.dispose();
    await fourth?.dispose();
    await third?.dispose();
    await client?.dispose();
    await host?.dispose();
    if (await hostDirectory.exists()) {
      await hostDirectory.delete(recursive: true);
    }
    if (await clientDirectory.exists()) {
      await clientDirectory.delete(recursive: true);
    }
    if (await thirdDirectory.exists()) {
      await thirdDirectory.delete(recursive: true);
    }
    if (await fourthDirectory.exists()) {
      await fourthDirectory.delete(recursive: true);
    }
  });

  test(
    'pairs over the LAN and queues messages during relay downtime',
    () async {
      host = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => hostDirectory,
        configuredRelayPort: 0,
      );
      await host!.initialize(
        const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
      );
      final code = await host!.startRelay();
      final port = host!.relayPort;
      expect(port, isNotNull);

      await preferences.setString('apc_local_chat_device_id', 'client-device');
      client = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => clientDirectory,
        configuredRelayPort: 0,
      );
      await client!.initialize(
        const ChatIdentity(id: 2, name: 'Atelier', role: 'production'),
      );
      await client!.connectToRelay(
        host: '127.0.0.1',
        pairingCode: code,
        port: port,
      );

      expect(
        client!.participants.map((participant) => participant.id),
        containsAll([1, 2]),
      );
      final conversation = await host!.createConversation(
        memberIds: const [2],
        name: '',
      );
      expect(conversation.isGroup, isFalse);

      await client!.sync();
      final message = await client!.sendMessage(
        conversationId: conversation.id,
        text: 'Bonjour depuis le poste atelier',
        reference: const ChatReference(
          type: 'Commande',
          label: 'APC-2026-001',
          entityId: 17,
          details: {'Client': 'Client exemple'},
        ),
      );
      expect(message.pending, isFalse);
      expect(host!.messages.single.text, 'Bonjour depuis le poste atelier');
      expect(host!.messages.single.reference?.label, 'APC-2026-001');
      expect(host!.messages.single.reference?.entityId, 17);
      expect(
        host!.messages.single.reference?.details['Client'],
        'Client exemple',
      );

      await client!.markRead(conversation.id);
      expect(host!.conversations.single.lastReadAt.keys, contains(2));

      await client!.deleteMessage(message.id);
      expect(host!.messages.single.deleted, isTrue);

      await preferences.setString('apc_local_chat_device_id', 'third-device');
      third = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => thirdDirectory,
        configuredRelayPort: 0,
      );
      await third!.initialize(
        const ChatIdentity(id: 3, name: 'Secrétariat', role: 'secretary'),
      );
      await third!.connectToRelay(
        host: '127.0.0.1',
        pairingCode: code,
        port: port,
      );
      await preferences.setString('apc_local_chat_device_id', 'fourth-device');
      fourth = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => fourthDirectory,
        configuredRelayPort: 0,
      );
      await fourth!.initialize(
        const ChatIdentity(id: 4, name: 'Comptabilité', role: 'accounting'),
      );
      await fourth!.connectToRelay(
        host: '127.0.0.1',
        pairingCode: code,
        port: port,
      );
      final group = await client!.createConversation(
        memberIds: const [3, 4],
        name: 'Atelier',
      );
      expect(group.isGroup, isTrue);
      await client!.sync();
      final groupMessage = await client!.sendMessage(
        conversationId: group.id,
        text: 'Commande prête',
      );
      await third!.sync();
      await fourth!.sync();
      expect(third!.messages.any((item) => item.id == groupMessage.id), isTrue);
      expect(
        fourth!.messages.any((item) => item.id == groupMessage.id),
        isTrue,
      );

      final voiceSource = File(
        '${clientDirectory.path}${Platform.pathSeparator}voice.m4a',
      );
      await voiceSource.writeAsBytes(List<int>.generate(256, (index) => index));
      final voiceMessage = await client!.sendVoiceMessage(
        conversationId: group.id,
        source: voiceSource,
        durationMs: LocalCommunicationsService.maxVoiceMessageDurationMs,
        reference: const ChatReference(
          type: 'Commande',
          label: 'APC-2026-001',
          entityId: 17,
          details: {'Client': 'Client exemple'},
        ),
      );
      expect(voiceMessage.hasAudio, isTrue);
      expect(
        voiceMessage.audioDurationMs,
        LocalCommunicationsService.maxVoiceMessageDurationMs,
      );
      expect(voiceMessage.reference?.entityId, 17);
      expect(voiceMessage.pending, isFalse);
      expect(
        await host!.audioFileFor(voiceMessage).then((file) => file.exists()),
        isTrue,
      );
      final clientAudioFile = await client!.audioFileFor(voiceMessage);
      await clientAudioFile.delete();
      expect(
        await client!.audioFileFor(voiceMessage).then((file) => file.length()),
        256,
      );
      final relayAudioFile = await host!.audioFileFor(voiceMessage);
      await relayAudioFile.delete();
      await clientAudioFile.delete();
      final restoreRelayAudio = Future<void>.delayed(
        const Duration(milliseconds: 700),
        () async {
          await relayAudioFile.writeAsBytes(
            List<int>.generate(256, (index) => index),
          );
        },
      );
      final recoveredAudio = await client!.audioFileFor(voiceMessage);
      await restoreRelayAudio;
      expect(await recoveredAudio.length(), 256);
      await expectLater(
        client!.sendVoiceMessage(
          conversationId: group.id,
          source: voiceSource,
          durationMs: LocalCommunicationsService.maxVoiceMessageDurationMs + 1,
        ),
        throwsA(isA<FormatException>()),
      );

      await host!.stopRelay();
      await preferences.setString('apc_local_chat_device_id', 'host-device');
      restoredHost = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => hostDirectory,
        configuredRelayPort: 0,
      );
      await restoredHost!.initialize(
        const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
      );
      expect(restoredHost!.ownsRelayData, isTrue);
      expect(
        restoredHost!.conversations.any((item) => item.id == group.id),
        isFalse,
      );

      final queuedMessage = await client!.sendMessage(
        conversationId: group.id,
        text: 'Envoyé après le retour du relais',
      );
      expect(queuedMessage.pending, isTrue);

      final newCode = await host!.startRelay();
      final newPort = host!.relayPort;
      await client!.connectToRelay(
        host: '127.0.0.1',
        pairingCode: newCode,
        port: newPort,
      );
      expect(
        client!.messages
            .singleWhere((item) => item.id == queuedMessage.id)
            .pending,
        isFalse,
        reason: 'lastError=${client!.lastError}',
      );
      await third!.connectToRelay(
        host: '127.0.0.1',
        pairingCode: newCode,
        port: newPort,
      );
      expect(
        third!.messages.any((item) => item.id == queuedMessage.id),
        isTrue,
      );
    },
  );

  test('rejects relay addresses outside a private IPv4 network', () async {
    host = LocalCommunicationsService(
      secretStorage: secretStorage,
      preferences: preferences,
      directoryProvider: () async => hostDirectory,
    );
    await host!.initialize(
      const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
    );

    await expectLater(
      host!.connectToRelay(host: '8.8.8.8', pairingCode: '00000000'),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'new workstations need one approval and then connect automatically',
    () async {
      host = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => hostDirectory,
        configuredRelayPort: 0,
      );
      await host!.initialize(
        const ChatIdentity(id: 1, name: 'Admin', role: 'admin'),
      );
      await host!.startRelay();

      await preferences.setString(
        'apc_local_chat_device_id',
        'approved-client',
      );
      client = LocalCommunicationsService(
        secretStorage: secretStorage,
        preferences: preferences,
        directoryProvider: () async => clientDirectory,
        configuredRelayPort: 0,
      );
      await client!.initialize(
        const ChatIdentity(id: 2, name: 'Atelier', role: 'production'),
      );

      await client!.requestApproval(host: '127.0.0.1', port: host!.relayPort!);
      expect(client!.isConnected, isFalse);
      expect(host!.pendingDevices, hasLength(1));

      final requestId = host!.pendingDevices.single.requestId;
      await host!.approvePendingDevice(requestId);
      await client!.requestApproval(host: '127.0.0.1', port: host!.relayPort!);

      expect(client!.isConnected, isTrue);
      expect(
        client!.participants
            .singleWhere((participant) => participant.id == 1)
            .isOnline,
        isTrue,
      );
      expect(host!.pendingDevices, isEmpty);
    },
  );
}
