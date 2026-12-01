class ApiEndpoints {
  static const String serverOrigin = String.fromEnvironment(
    'APC_API_SERVER_URL',
    defaultValue: 'https://lartizan.alwaysdata.net',
  );
  static const String apiRoot = '$serverOrigin/api';
  static const String readiness = '$apiRoot/health';

  // Auth
  static const String login = '$apiRoot/auth/login';
  static const String logout = '$apiRoot/auth/logout';
  static const String me = '$apiRoot/auth/me';

  // Secrétariat
  static const String secretaryDashboard = '$apiRoot/secretary/dashboard';
  static const String secretaryCustomers = '$apiRoot/secretary/customers';
  static String secretaryCustomer(int id) => '$apiRoot/secretary/customers/$id';
  static String secretaryCustomerRestore(int id) =>
      '$apiRoot/secretary/customers/$id/restore';
  static String secretaryCustomerPermanentDelete(int id) =>
      '$apiRoot/secretary/customers/$id/permanent';
  static const String secretaryProducts = '$apiRoot/secretary/products';
  static const String secretaryOrders = '$apiRoot/secretary/orders';
  static const String secretaryOrderPreview =
      '$apiRoot/secretary/orders/preview';
  static const String secretaryInquiries = '$apiRoot/secretary/inquiries';
  static const String secretarySessionStatus =
      '$apiRoot/secretary/session/status';
  static const String secretarySessionStart =
      '$apiRoot/secretary/session/start';
  static const String secretarySessionResume =
      '$apiRoot/secretary/session/resume';
  static const String secretarySessionClose =
      '$apiRoot/secretary/session/close';
  static String secretarySessionOrders(int sessionId) =>
      '$apiRoot/secretary/session/$sessionId/orders';
  static String secretaryOrderResume(int id) =>
      '$apiRoot/secretary/orders/$id/resume';
  static String secretaryOrderStatus(Object id) =>
      '$apiRoot/secretary/orders/$id/status';
  static const String secretaryOrderHold = '$apiRoot/secretary/orders/hold';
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
  static const String productionOrders = '$apiRoot/production/orders';
  static String productionOrder(int orderId) =>
      '$apiRoot/production/orders/$orderId';
  static String productionOrderWorkflow(int orderId) =>
      '$apiRoot/production/orders/$orderId/workflow';

  // Comptabilité
  static const String accountingDashboard = '$apiRoot/accounting/dashboard';
  static const String accountingCashFlows = '$apiRoot/accounting/cash-flows';
  static const String accountingExpenses = '$apiRoot/accounting/expenses';
  static const String accountingPayments = '$apiRoot/accounting/payments';
  static const String accountingReceivables = '$apiRoot/accounting/receivables';
  static const String dailyRegisterCurrent =
      '$apiRoot/accounting/daily-register/current';
  static const String dailyRegisterOpen =
      '$apiRoot/accounting/daily-register/open';
  static const String dailyRegisterClose =
      '$apiRoot/accounting/daily-register/close';

  // Administration
  static const String adminDashboard = '$apiRoot/admin/dashboard';
  static const String adminReports = '$apiRoot/admin/reports';
  static const String adminDailyRegisters = '$apiRoot/admin/daily-registers';
  static const String adminCompany = '$apiRoot/admin/company';
  static const String adminPaymentMethods = '$apiRoot/admin/payment-methods';
  static const String adminFiscalYears = '$apiRoot/admin/fiscal-years';
  static String adminFiscalYear(Object id) => '$adminFiscalYears/$id';
  static String adminFiscalYearActivate(Object id) =>
      '${adminFiscalYear(id)}/activate';
  static String adminFiscalYearClose(Object id) =>
      '${adminFiscalYear(id)}/close';
  static const String adminUsers = '$apiRoot/admin/users';
  static String adminUser(Object id) => '$adminUsers/$id';
  static String adminUserToggleActive(Object id) =>
      '${adminUser(id)}/toggle-active';
  static const String adminRoles = '$apiRoot/admin/roles';
  static String adminRole(String slug) =>
      '$adminRoles/${Uri.encodeComponent(slug)}';
  static const String adminCatalog = '$apiRoot/admin/catalog';
  static const String adminStock = '$apiRoot/admin/stock';
  static String adminStockProduct(Object id) => '$adminStock/products/$id';
  static const String adminCatalogCategories =
      '$apiRoot/admin/catalog/categories';
  static String adminCatalogCategory(Object id) =>
      '$adminCatalogCategories/$id';
  static const String adminCatalogProducts = '$apiRoot/admin/catalog/products';
  static String adminCatalogProduct(Object id) => '$adminCatalogProducts/$id';
}
