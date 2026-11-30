import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/features/admin/presentation/users_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('user search is debounced and clear reloads all users', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final requests = <Uri>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: UsersScreen())),
        );
        await tester.pumpAndSettle();

        List<Uri> searchRequests() =>
            requests.where((uri) => uri.path.endsWith('/admin/users')).toList();
        expect(searchRequests(), hasLength(1));

        await tester.enterText(find.byType(TextField).first, 'Thierry');
        await tester.pump(const Duration(milliseconds: 249));
        expect(searchRequests(), hasLength(1));

        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        expect(searchRequests(), hasLength(2));
        expect(searchRequests().last.queryParameters['search'], 'Thierry');

        await tester.tap(find.byTooltip('Effacer la recherche'));
        await tester.pumpAndSettle();
        expect(searchRequests(), hasLength(3));
        expect(
          searchRequests().last.queryParameters.containsKey('search'),
          isFalse,
        );
      },
      () => MockClient((request) async {
        requests.add(request.url);
        final body = request.url.path.endsWith('/admin/roles')
            ? {'success': true, 'roles': <dynamic>[]}
            : {
                'success': true,
                'users': {
                  'data': <dynamic>[],
                  'current_page': 1,
                  'last_page': 1,
                  'total': 0,
                },
              };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });
}
