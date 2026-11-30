import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/core/network/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('reports a non-JSON successful response as an API error', () async {
    final client = ApiClient();

    await http.runWithClient(
      () async {
        await expectLater(
          client.get('https://api.example.test/api/auth/login'),
          throwsA(
            isA<ApiException>().having(
              (error) => error.message,
              'message',
              contains('contenu non JSON'),
            ),
          ),
        );
      },
      () => MockClient(
        (_) async => http.Response(
          '<html>JavaScript challenge</html>',
          200,
          headers: {'content-type': 'text/html'},
        ),
      ),
    );
  });

  test('readiness check rejects a non-API HTML challenge', () async {
    final client = ApiClient();

    await http.runWithClient(
      () async {
        await expectLater(
          client.checkServerReadiness(),
          throwsA(
            isA<ApiException>().having(
              (error) => error.message,
              'message',
              contains('contenu non JSON'),
            ),
          ),
        );
      },
      () => MockClient(
        (_) async => http.Response(
          '<html>JavaScript challenge</html>',
          200,
          headers: {'content-type': 'text/html'},
        ),
      ),
    );
  });

  test('readiness check accepts the API ready response', () async {
    final client = ApiClient();

    await http.runWithClient(
      () async {
        await expectLater(client.checkServerReadiness(), completes);
      },
      () => MockClient(
        (_) async => http.Response(
          '{"status":"ready"}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
  });

  test('accepts an empty no-content response', () async {
    final client = ApiClient();

    await http.runWithClient(() async {
      expect(await client.get('https://api.example.test/api/resource'), {});
    }, () => MockClient((_) async => http.Response('', 204)));
  });
}
