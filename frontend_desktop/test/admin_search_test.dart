import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/features/admin/presentation/catalog_screen.dart';
import 'package:frontend_desktop/features/admin/presentation/reports_screen.dart';
import 'package:frontend_desktop/features/admin/presentation/stock_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final screen in [
    (name: 'catalog', path: '/admin/catalog', widget: const CatalogScreen()),
    (name: 'stock', path: '/admin/stock', widget: const StockScreen()),
  ]) {
    testWidgets('${screen.name} search is debounced and clear reloads all', (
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
            MaterialApp(home: Scaffold(body: screen.widget)),
          );
          await tester.pumpAndSettle();

          List<Uri> searchRequests() =>
              requests.where((uri) => uri.path.endsWith(screen.path)).toList();
          expect(searchRequests(), hasLength(1));

          await tester.enterText(find.byType(TextField).first, 'Papier');
          await tester.pump(const Duration(milliseconds: 249));
          expect(searchRequests(), hasLength(1));

          await tester.pump(const Duration(milliseconds: 1));
          await tester.pumpAndSettle();
          expect(searchRequests(), hasLength(2));
          expect(searchRequests().last.queryParameters['search'], 'Papier');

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
          final body = {
            'success': true,
            'categories': <dynamic>[],
            'products': {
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

  testWidgets('reports show financial summaries for the selected exercise', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: ReportsScreen())),
        );
        await tester.pumpAndSettle();

        expect(find.text('Rapports de gestion'), findsOneWidget);
        expect(find.text('Synthèse'), findsOneWidget);
        expect(find.text('Évolution mensuelle'), findsOneWidget);

        await tester.tap(find.text('Trésorerie'));
        await tester.pumpAndSettle();
        expect(find.text('Mouvements mensuels de trésorerie'), findsOneWidget);
        expect(find.text('Encaissements par mode de paiement'), findsOneWidget);
      },
      () => MockClient((request) async {
        final body = request.url.path.endsWith('/admin/fiscal-years')
            ? {
                'success': true,
                'fiscal_years': [
                  {
                    'id': 1,
                    'name': 'Exercice test',
                    'code': 'TEST-2026',
                    'is_active': true,
                    'start_date': '2026-01-01',
                    'end_date': '2026-12-31',
                  },
                ],
              }
            : {
                'success': true,
                'company': {'name': 'Africa Print Communication'},
                'fiscal_year': {
                  'id': 1,
                  'name': 'Exercice test',
                  'code': 'TEST-2026',
                  'start_date': '2026-01-01',
                  'end_date': '2026-12-31',
                },
                'summary': {
                  'orders_count': 0,
                  'sales_total': 0,
                  'payments_total': 0,
                  'receivables_total': 0,
                  'average_order_total': 0,
                  'quotes_count': 0,
                  'open_receivables_count': 0,
                  'cash_in_total': 0,
                  'cash_out_total': 0,
                  'cash_balance': 0,
                },
                'monthly': <dynamic>[],
                'order_statuses': <String, dynamic>{},
                'payment_methods': <dynamic>[],
                'top_customers': <dynamic>[],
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
