import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/core/services/local_file_transfer_service.dart';

void main() {
  group('LocalFileTransferService.safeFileSegment', () {
    test('replaces path separators and Windows-invalid characters', () {
      final segment = LocalFileTransferService.safeFileSegment(
        r'..\..\client/name:final?.pdf',
      );

      expect(segment, isNot(contains(r'\')));
      expect(segment, isNot(contains('/')));
      expect(segment, isNot(contains(':')));
      expect(segment, isNot(contains('?')));
      expect(segment, isNot('..'));
    });

    test('protects reserved Windows device names', () {
      expect(LocalFileTransferService.safeFileSegment('CON'), '_CON');
      expect(LocalFileTransferService.safeFileSegment('Lpt1.txt'), '_Lpt1.txt');
    });

    test('returns a usable fallback for empty or trailing-dot names', () {
      expect(LocalFileTransferService.safeFileSegment(''), 'Sans nom');
      expect(LocalFileTransferService.safeFileSegment('design.'), 'design');
    });
  });

  test('direct receiver search rejects non-IPv4 addresses', () async {
    final service = LocalFileTransferService();

    await expectLater(
      service.discoverReceiverAt('not-an-ip'),
      throwsA(isA<FormatException>()),
    );
  });
}
