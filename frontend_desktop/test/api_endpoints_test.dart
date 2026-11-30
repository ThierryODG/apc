import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/core/constants/api_endpoints.dart';

void main() {
  const configuredOrigin = String.fromEnvironment(
    'APC_API_SERVER_URL',
    defaultValue: 'https://drope.page.gd',
  );

  test('all endpoint groups use the configured API root', () {
    expect(ApiEndpoints.serverOrigin, configuredOrigin);
    expect(ApiEndpoints.apiRoot, '$configuredOrigin/api');
    expect(ApiEndpoints.readiness, '$configuredOrigin/api/health');
    expect(ApiEndpoints.login, '$configuredOrigin/api/auth/login');
    expect(
      ApiEndpoints.productionOrderWorkflow(42),
      '$configuredOrigin/api/production/orders/42/workflow',
    );
    expect(
      ApiEndpoints.secretaryOrderStatus(42),
      '$configuredOrigin/api/secretary/orders/42/status',
    );
    expect(
      ApiEndpoints.adminFiscalYearActivate(2026),
      '$configuredOrigin/api/admin/fiscal-years/2026/activate',
    );
    expect(
      ApiEndpoints.adminCatalogProduct(17),
      '$configuredOrigin/api/admin/catalog/products/17',
    );
    expect(
      ApiEndpoints.adminRole('production-atelier'),
      '$configuredOrigin/api/admin/roles/production-atelier',
    );
  });
}
