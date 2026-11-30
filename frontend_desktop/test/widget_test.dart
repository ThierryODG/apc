import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/app.dart';
import 'package:frontend_desktop/core/services/local_file_transfer_service.dart';

void main() {
  testWidgets('App smoke test — renders ApcApp', (WidgetTester tester) async {
    await tester.pumpWidget(const ApcApp());
    expect(find.byType(ApcApp), findsOneWidget);
  });

  testWidgets('notifies when a file transfer completes', (
    WidgetTester tester,
  ) async {
    final service = LocalFileTransferService.instance;
    final originalJobs = service.jobs.value;
    service.jobs.value = [];
    await tester.pumpWidget(const ApcApp());

    const queued = TransferJob(
      id: 'transfer-1',
      path: 'commande.pdf',
      peerId: 'atelier-1',
      peerName: 'Atelier',
      fileName: 'commande.pdf',
      size: 12,
      metadata: {},
      createdAt: '2026-01-01T10:00:00',
      status: TransferJobStatus.queued,
    );
    service.jobs.value = [queued];
    await tester.pump();
    service.jobs.value = [
      queued.copyWith(status: TransferJobStatus.sent, progress: 1),
    ];
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('Fichier envoyé à Atelier : commande.pdf.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    service.jobs.value = originalJobs;
  });

  testWidgets('notifies when a file is received', (WidgetTester tester) async {
    final service = LocalFileTransferService.instance;
    final originalReceived = service.received.value;
    service.received.value = [];
    await tester.pumpWidget(const ApcApp());

    service.received.value = [
      const ReceivedTransfer(
        id: 'received-1',
        path: 'reçu.pdf',
        fileName: 'reçu.pdf',
        orderNumber: 'CMD-1',
        customer: 'Client',
        category: 'Impression',
        receivedAt: '2026-01-01T10:00:00',
        size: 12,
      ),
    ];
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('Nouveau fichier reçu pour CMD-1 : reçu.pdf.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    service.received.value = originalReceived;
  });
}
