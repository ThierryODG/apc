import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/core/services/local_file_transfer_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'receives authenticated encrypted files without allowing path traversal',
    () async {
      SharedPreferences.setMockInitialValues({});
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'apc-transfer-test-',
      );
      final secrets = _MemoryTransferSecretStorage();
      final service = LocalFileTransferService(secretStorage: secrets);
      addTearDown(() async {
        await service.dispose();
        await temporaryDirectory.delete(recursive: true);
      });

      await service.initialize();
      await service.configureReceiver(
        enabled: true,
        directory: temporaryDirectory.path,
        name: 'Poste test',
      );
      final today = DateTime.now();
      final date =
          '${today.year.toString().padLeft(4, '0')}-'
          '${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}';
      final dailyDirectory = Directory(
        '${temporaryDirectory.path}${Platform.pathSeparator}'
        'Impressions du jour - $date',
      );
      expect(await dailyDirectory.exists(), isTrue);
      final pairingCode = await service.receiverPairingCode();
      const transferId = 'test-transfer';
      const fileBytes = 'données de production';
      final metadata = {
        'transfer_id': transferId,
        'file_name': '../../plan.pdf',
        'size': utf8.encode(fileBytes).length,
        'order_date': '2025-03-04',
        'order_number': 'CMD-42',
        'customer': '../../hors-dossier',
        'category': '../catégorie',
        'product': 'Bâche',
        'dimensions': '2 x 1',
        'support': 'PVC',
      };

      final response = await _upload(
        port: service.receiverPort!,
        key: base64Url.decode(pairingCode),
        transferId: transferId,
        metadata: metadata,
        fileBytes: utf8.encode(fileBytes),
      );

      expect(response.statusCode, HttpStatus.created);
      final files = await temporaryDirectory
          .list(recursive: true)
          .where((entity) => entity is File)
          .cast<File>()
          .toList();
      expect(files, hasLength(1));
      expect(
        files.single.path,
        startsWith('${dailyDirectory.path}${Platform.pathSeparator}'),
      );
      expect(await files.single.readAsString(), fileBytes);
      expect(
        files.single.path,
        isNot(contains('${Platform.pathSeparator}..${Platform.pathSeparator}')),
      );
    },
  );

  test('rejects file metadata encrypted with an unpaired key', () async {
    SharedPreferences.setMockInitialValues({});
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'apc-transfer-auth-test-',
    );
    final secrets = _MemoryTransferSecretStorage();
    final service = LocalFileTransferService(secretStorage: secrets);
    addTearDown(() async {
      await service.dispose();
      await temporaryDirectory.delete(recursive: true);
    });

    await service.initialize();
    await service.configureReceiver(
      enabled: true,
      directory: temporaryDirectory.path,
      name: 'Poste test',
    );
    final response = await _upload(
      port: service.receiverPort!,
      key: List<int>.filled(32, 7),
      transferId: 'unauthorized-transfer',
      metadata: {
        'transfer_id': 'unauthorized-transfer',
        'file_name': 'secret.pdf',
        'size': 0,
      },
      fileBytes: const [],
    );

    expect(response.statusCode, HttpStatus.unauthorized);
    final files = await temporaryDirectory
        .list(recursive: true)
        .where((entity) => entity is File)
        .toList();
    expect(files, isEmpty);
  });

  test('rejects file chunks authenticated for a different transfer', () async {
    SharedPreferences.setMockInitialValues({});
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'apc-transfer-chunk-auth-test-',
    );
    final secrets = _MemoryTransferSecretStorage();
    final service = LocalFileTransferService(secretStorage: secrets);
    addTearDown(() async {
      await service.dispose();
      await temporaryDirectory.delete(recursive: true);
    });

    await service.initialize();
    await service.configureReceiver(
      enabled: true,
      directory: temporaryDirectory.path,
      name: 'Poste test',
    );
    final response = await _upload(
      port: service.receiverPort!,
      key: base64Url.decode(await service.receiverPairingCode()),
      transferId: 'different-transfer',
      metadata: {
        'transfer_id': 'expected-transfer',
        'file_name': 'design.pdf',
        'size': 4,
      },
      fileBytes: utf8.encode('data'),
    );

    expect(response.statusCode, HttpStatus.unauthorized);
    final files = await temporaryDirectory
        .list(recursive: true)
        .where((entity) => entity is File)
        .toList();
    expect(files, isEmpty);
  });

  test('pairs a sender and transfers a queued file to the receiver', () async {
    SharedPreferences.setMockInitialValues({
      'file_transfer_device_id': 'receiver-device',
    });
    final receiverPreferences = await SharedPreferences.getInstance();
    SharedPreferences.setMockInitialValues({
      'file_transfer_device_id': 'sender-device',
    });
    final senderPreferences = await SharedPreferences.getInstance();
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'apc-transfer-pair-test-',
    );
    final receiverStorage = _MemoryTransferSecretStorage();
    final senderStorage = _MemoryTransferSecretStorage();
    final receiver = LocalFileTransferService(
      secretStorage: receiverStorage,
      preferences: receiverPreferences,
    );
    final sender = LocalFileTransferService(
      secretStorage: senderStorage,
      preferences: senderPreferences,
      supportDirectoryProvider: () async => temporaryDirectory,
    );
    addTearDown(() async {
      await sender.dispose();
      await receiver.dispose();
      await temporaryDirectory.delete(recursive: true);
    });

    await receiver.initialize();
    final destination = Directory(
      '${temporaryDirectory.path}${Platform.pathSeparator}received',
    );
    await receiver.configureReceiver(
      enabled: true,
      directory: destination.path,
      name: 'Poste impression',
    );
    await sender.initialize();
    final peer = TransferPeer(
      deviceId: 'receiver-device',
      name: 'Poste impression',
      address: '127.0.0.1',
      port: receiver.receiverPort!,
    );
    await sender.pairReceiver(peer, await receiver.receiverPairingCode());
    sender.peers.value = [];

    final source = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}maquette.pdf',
    );
    const content = 'fichier transmis en local';
    await source.writeAsString(content);
    final job = await sender.enqueueFile(
      path: source.path,
      peer: peer,
      metadata: {
        'order_number': 'CMD-100',
        'order_date': '2025-03-04',
        'customer': 'Client test',
        'category': 'Affiches',
        'product': 'Impression',
      },
    );

    for (
      var attempt = 0;
      attempt < 100 &&
          sender.jobs.value.firstWhere((item) => item.id == job.id).status !=
              TransferJobStatus.sent;
      attempt++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(
      sender.jobs.value.firstWhere((item) => item.id == job.id).status,
      TransferJobStatus.sent,
    );
    final receivedFiles = await destination
        .list(recursive: true)
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    expect(receivedFiles, hasLength(1));
    expect(await receivedFiles.single.readAsString(), content);
    expect(await source.exists(), isTrue);
  });
}

Future<HttpClientResponse> _upload({
  required int port,
  required List<int> key,
  required String transferId,
  required Map<String, dynamic> metadata,
  required List<int> fileBytes,
}) async {
  final cipher = AesGcm.with256bits();
  final metadataBox = await cipher.encrypt(
    utf8.encode(jsonEncode(metadata)),
    secretKey: SecretKey(key),
  );
  final client = HttpClient();
  final request = await client.postUrl(
    Uri(scheme: 'http', host: '127.0.0.1', port: port, path: '/upload'),
  );
  request.headers
    ..set(HttpHeaders.contentTypeHeader, 'application/octet-stream')
    ..set(
      'X-APC-Metadata',
      base64UrlEncode([
        ...metadataBox.nonce,
        ...metadataBox.mac.bytes,
        ...metadataBox.cipherText,
      ]),
    );
  if (fileBytes.isNotEmpty) {
    final encryptedChunk = await cipher.encrypt(
      fileBytes,
      secretKey: SecretKey(key),
      aad: utf8.encode('$transferId:0'),
    );
    final record = [
      ...encryptedChunk.nonce,
      ...encryptedChunk.mac.bytes,
      ...encryptedChunk.cipherText,
    ];
    final length = ByteData(4)..setUint32(0, record.length);
    request.add([...length.buffer.asUint8List(), ...record]);
  }
  final response = await request.close();
  await response.drain<void>();
  client.close(force: true);
  return response;
}

class _MemoryTransferSecretStorage implements TransferSecretStorage {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
