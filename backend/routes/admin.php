<?php

use App\Http\Controllers\Admin\CompanyController;
use App\Http\Controllers\Admin\DashboardController;
use App\Http\Controllers\Admin\DatabaseBackupController;
use App\Http\Controllers\Admin\FiscalYearController;
use App\Http\Controllers\Admin\ProductCatalogController;
use App\Http\Controllers\Admin\ProductionMonitorController;
use App\Http\Controllers\Admin\ReportController;
use App\Http\Controllers\Admin\RoleController;
use App\Http\Controllers\Admin\SalesController;
use App\Http\Controllers\Admin\StockController;
use App\Http\Controllers\Admin\UserController;
use App\Http\Controllers\SettingsAccessController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| Routes réservées à l'Administrateur
| Préfixe automatique : /api/admin
|--------------------------------------------------------------------------
*/

Route::middleware(['auth:sanctum', 'role:admin'])->group(function () {
    Route::get('/database/backup', [DatabaseBackupController::class, 'download']);
    Route::post('/database/restore/preview', [
        DatabaseBackupController::class,
        'previewRestore',
    ]);
    Route::post('/database/restore', [DatabaseBackupController::class, 'restore']);
    Route::get('/settings/access-password', [SettingsAccessController::class, 'show']);
    Route::put('/settings/access-password', [SettingsAccessController::class, 'update']);

    // Dashboard Direction / Administration
    Route::get('/dashboard', [DashboardController::class, 'index']);
    Route::get('/reports', [ReportController::class, 'index']);
    Route::get('/daily-registers', [ReportController::class, 'dailyRegisters']);
    Route::middleware('fiscal.active')->group(function () {
        Route::get('/sales', [SalesController::class, 'index']);
        Route::get('/sales/{order}/ticket', [SalesController::class, 'ticket']);
        Route::get('/production/monitor', [ProductionMonitorController::class, 'index']);
    });

    // Paramètres de l'entreprise (Nom, IFU, RCCM, Contacts, Logo, Pied de page reçu)
    Route::get('/company', [CompanyController::class, 'show']);
    Route::put('/company', [CompanyController::class, 'update']);
    Route::post('/company/logo', [CompanyController::class, 'uploadLogo']);
    Route::get('/payment-methods', [CompanyController::class, 'paymentMethods']);
    Route::put('/payment-methods', [CompanyController::class, 'updatePaymentMethods']);

    // Gestion des Exercices / Années d'activité (ex: 2025-2026)
    Route::get('/fiscal-years', [FiscalYearController::class, 'index']);
    Route::post('/fiscal-years', [FiscalYearController::class, 'store']);
    Route::put('/fiscal-years/{fiscalYear}', [FiscalYearController::class, 'update']);
    Route::delete('/fiscal-years/{fiscalYear}', [FiscalYearController::class, 'destroy']);
    Route::post('/fiscal-years/{fiscalYear}/activate', [FiscalYearController::class, 'activate']);
    Route::post('/fiscal-years/{fiscalYear}/close', [FiscalYearController::class, 'close']);

    // Gestion des Utilisateurs & Profils (Secrétaire, Comptabilité, Admin)
    Route::get('/users', [UserController::class, 'index']);
    Route::get('/roles', [RoleController::class, 'index']);
    Route::post('/roles', [RoleController::class, 'store']);
    Route::put('/roles/{role}', [RoleController::class, 'update']);
    Route::delete('/roles/{role}', [RoleController::class, 'destroy']);
    Route::post('/users', [UserController::class, 'store']);
    Route::put('/users/{user}', [UserController::class, 'update']);
    Route::put('/users/{user}/service-end-time', [UserController::class, 'updateServiceEndTime']);
    Route::patch('/users/{user}/toggle-active', [UserController::class, 'toggleActive']);

    // Gestion du catalogue produits & prestations
    Route::get('/catalog', [ProductCatalogController::class, 'index']);
    Route::post('/catalog/categories', [ProductCatalogController::class, 'storeCategory']);
    Route::put('/catalog/categories/{category}', [ProductCatalogController::class, 'updateCategory']);
    Route::delete('/catalog/categories/{category}', [ProductCatalogController::class, 'destroyCategory']);
    Route::post('/catalog/products', [ProductCatalogController::class, 'storeProduct']);
    Route::put('/catalog/products/{product}', [ProductCatalogController::class, 'updateProduct']);
    Route::delete('/catalog/products/{product}', [ProductCatalogController::class, 'destroyProduct']);

    // Inventaire séparé du catalogue afin de limiter les écritures aux champs de stock.
    Route::get('/stock', [ProductCatalogController::class, 'index']);
    Route::put('/stock/products/{product}', [StockController::class, 'updateProduct']);
});
