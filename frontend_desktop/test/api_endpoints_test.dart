import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/core/constants/api_endpoints.dart';

void main() {
  const configuredOrigin = String.fromEnvironment(
    'APC_API_SERVER_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  final expectedOrigin = ApiEndpoints.resolveServerOrigin(configuredOrigin);

  test('all endpoint groups use the configured API root', () {
    expect(ApiEndpoints.serverOrigin, expectedOrigin);
    expect(ApiEndpoints.apiRoot, '$expectedOrigin/api');
    expect(ApiEndpoints.readiness, '$expectedOrigin/api/health');
    expect(ApiEndpoints.login, '$expectedOrigin/api/auth/login');
    expect(
      ApiEndpoints.productionOrderWorkflow(42),
      '$expectedOrigin/api/production/orders/42/workflow',
    );
    expect(
      ApiEndpoints.secretaryOrderStatus(42),
      '$expectedOrigin/api/secretary/orders/42/status',
    );
    expect(
      ApiEndpoints.adminFiscalYearActivate(2026),
      '$expectedOrigin/api/admin/fiscal-years/2026/activate',
    );
    expect(
      ApiEndpoints.adminCatalogProduct(17),
      '$expectedOrigin/api/admin/catalog/products/17',
    );
    expect(
      ApiEndpoints.adminRole('production-atelier'),
      '$expectedOrigin/api/admin/roles/production-atelier',
    );
  });

  test(
    'uses HTTP for local addresses, including addresses without a scheme',
    () {
      expect(
        ApiEndpoints.resolveServerOrigin('http://127.0.0.1:8000'),
        'http://127.0.0.1:8000',
      );
      expect(
        ApiEndpoints.resolveServerOrigin('localhost:8000'),
        'http://localhost:8000',
      );
      expect(
        ApiEndpoints.resolveServerOrigin('https://[::1]:8000'),
        'http://[::1]:8000',
      );
    },
  );

  test(
    'uses HTTPS for remote addresses regardless of their supplied scheme',
    () {
      expect(
        ApiEndpoints.resolveServerOrigin('http://lartizan.alwaysdata.net'),
        'https://lartizan.alwaysdata.net',
      );
      expect(
        ApiEndpoints.resolveServerOrigin('lartizan.alwaysdata.net'),
        'https://lartizan.alwaysdata.net',
      );
    },
  );

  test('rejects an empty or invalid server address', () {
    expect(
      () => ApiEndpoints.resolveServerOrigin(''),
      throwsA(isA<FormatException>()),
    );
  });
}
