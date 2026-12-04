class ApiEndpoints {
  static const String _configuredServerOrigin = String.fromEnvironment(
    'APC_API_SERVER_URL',
    defaultValue: 'https://lartizan.alwaysdata.net',
    // defaultValue: 'http://127.0.0.1:8000',
  );
  static final String serverOrigin = resolveServerOrigin(
    _configuredServerOrigin,
  );
  static final String apiRoot = '$serverOrigin/api';
  static final String readiness = '$apiRoot/health';

  // Auth
  static final String login = '$apiRoot/auth/login';
  static final String logout = '$apiRoot/auth/logout';
  static final String me = '$apiRoot/auth/me';

  // Secrétariat
  static final String secretaryDashboard = '$apiRoot/secretary/dashboard';
  static final String secretaryCustomers = '$apiRoot/secretary/customers';
  static String secretaryCustomer(int id) => '$apiRoot/secretary/customers/$id';
  static String secretaryCustomerRestore(int id) =>
      '$apiRoot/secretary/customers/$id/restore';
  static String secretaryCustomerPermanentDelete(int id) =>
      '$apiRoot/secretary/customers/$id/permanent';
  static final String secretaryProducts = '$apiRoot/secretary/products';
  static final String secretaryOrders = '$apiRoot/secretary/orders';
  static final String secretaryOrderPreview =
      '$apiRoot/secretary/orders/preview';
  static final String secretaryInquiries = '$apiRoot/secretary/inquiries';
  static final String secretarySessionStatus =
      '$apiRoot/secretary/session/status';
  static final String secretarySessionStart =
      '$apiRoot/secretary/session/start';
  static final String secretarySessionResume =
      '$apiRoot/secretary/session/resume';
  static final String secretarySessionClose =
      '$apiRoot/secretary/session/close';
  static String secretarySessionOrders(int sessionId) =>
      '$apiRoot/secretary/session/$sessionId/orders';
  static String secretaryOrderResume(int id) =>
      '$apiRoot/secretary/orders/$id/resume';
  static String secretaryOrderStatus(Object id) =>
      '$apiRoot/secretary/orders/$id/status';
  static final String secretaryOrderHold = '$apiRoot/secretary/orders/hold';
  static String secretaryOrderDraft(int id) =>
      '$apiRoot/secretary/orders/$id/draft';
  static String secretaryReceipt(int orderId) =>
      '$apiRoot/secretary/orders/$orderId/receipt';
  static String secretaryOrderPayment(int orderId) =>
      '$apiRoot/secretary/orders/$orderId/payments';
  static String secretaryOrder(int orderId) =>
      '$apiRoot/secretary/orders/$orderId';
  static String secretaryOrderCancel(int orderId) =>
      '$apiRoot/secretary/orders/$orderId/cancel';

  // Production
  static final String productionOrders = '$apiRoot/production/orders';
  static String productionOrder(int orderId) =>
      '$apiRoot/production/orders/$orderId';
  static String productionOrderArchive(int orderId) =>
      '$apiRoot/production/orders/$orderId/archive';
  static String productionOrderWorkflow(int orderId) =>
      '$apiRoot/production/orders/$orderId/workflow';

  // Comptabilité
  static final String accountingDashboard = '$apiRoot/accounting/dashboard';
  static final String accountingCashFlows = '$apiRoot/accounting/cash-flows';
  static final String accountingExpenses = '$apiRoot/accounting/expenses';
  static final String accountingPayments = '$apiRoot/accounting/payments';
  static final String accountingReceivables = '$apiRoot/accounting/receivables';
  static final String dailyRegisterCurrent =
      '$apiRoot/accounting/daily-register/current';
  static final String dailyRegisterOpen =
      '$apiRoot/accounting/daily-register/open';
  static final String dailyRegisterClose =
      '$apiRoot/accounting/daily-register/close';

  // Administration
  static final String adminDashboard = '$apiRoot/admin/dashboard';
  static final String adminReports = '$apiRoot/admin/reports';
  static final String adminSales = '$apiRoot/admin/sales';
  static String adminSaleTicket(Object orderId) =>
      '$adminSales/$orderId/ticket';
  static final String adminProductionMonitor =
      '$apiRoot/admin/production/monitor';
  static final String adminDailyRegisters = '$apiRoot/admin/daily-registers';
  static final String adminCompany = '$apiRoot/admin/company';
  static final String adminSettingsAccessPassword =
      '$apiRoot/admin/settings/access-password';
  static final String settingsAccessPasswordStatus =
      '$apiRoot/settings/access-password/status';
  static final String settingsAccessPasswordVerify =
      '$apiRoot/settings/access-password/verify';
  static final String localCommunicationsReferences =
      '$apiRoot/local-communications/references';
  static final String adminPaymentMethods = '$apiRoot/admin/payment-methods';
  static final String adminDatabaseBackup = '$apiRoot/admin/database/backup';
  static final String adminDatabaseRestorePreview =
      '$apiRoot/admin/database/restore/preview';
  static final String adminDatabaseRestore = '$apiRoot/admin/database/restore';
  static final String adminFiscalYears = '$apiRoot/admin/fiscal-years';
  static String adminFiscalYear(Object id) => '$adminFiscalYears/$id';
  static String adminFiscalYearActivate(Object id) =>
      '${adminFiscalYear(id)}/activate';
  static String adminFiscalYearClose(Object id) =>
      '${adminFiscalYear(id)}/close';
  static final String adminUsers = '$apiRoot/admin/users';
  static String adminUser(Object id) => '$adminUsers/$id';
  static String adminUserToggleActive(Object id) =>
      '${adminUser(id)}/toggle-active';
  static final String adminRoles = '$apiRoot/admin/roles';
  static String adminRole(String slug) =>
      '$adminRoles/${Uri.encodeComponent(slug)}';
  static final String adminCatalog = '$apiRoot/admin/catalog';
  static final String adminStock = '$apiRoot/admin/stock';
  static String adminStockProduct(Object id) => '$adminStock/products/$id';
  static final String adminCatalogCategories =
      '$apiRoot/admin/catalog/categories';
  static String adminCatalogCategory(Object id) =>
      '$adminCatalogCategories/$id';
  static final String adminCatalogProducts = '$apiRoot/admin/catalog/products';
  static String adminCatalogProduct(Object id) => '$adminCatalogProducts/$id';

  static String resolveServerOrigin(String configuredOrigin) {
    final trimmedOrigin = configuredOrigin.trim();
    final uri = Uri.tryParse(
      trimmedOrigin.contains('://') ? trimmedOrigin : '//$trimmedOrigin',
    );
    if (uri == null || uri.host.isEmpty) {
      throw FormatException(
        'APC_API_SERVER_URL doit contenir un nom d’hôte ou une adresse IP.',
        configuredOrigin,
      );
    }

    final host = uri.host.toLowerCase();
    final isLocalhost =
        host == 'localhost' ||
        host.endsWith('.localhost') ||
        host == '::1' ||
        host.startsWith('127.');
    return uri.replace(scheme: isLocalhost ? 'http' : 'https').origin;
  }
}
