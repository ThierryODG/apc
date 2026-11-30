<?php

use App\Http\Controllers\Secretary\CustomerController;
use App\Http\Controllers\Secretary\DashboardController;
use App\Http\Controllers\Secretary\InquiryController;
use App\Http\Controllers\Secretary\OrderController;
use App\Http\Controllers\Secretary\ProductController;
use App\Http\Controllers\Secretary\ReceiptController;
use App\Http\Controllers\Secretary\WorkSessionController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| Routes réservées au Secrétariat (Guichet / Caisse POS inspiré d'Aronium)
| Préfixe automatique : /api/secretary
|--------------------------------------------------------------------------
*/

Route::middleware(['auth:sanctum', 'role:secretary'])->prefix('session')->group(function () {
    Route::get('/status', [WorkSessionController::class, 'status']);
    Route::post('/start', [WorkSessionController::class, 'start']);
    Route::post('/resume', [WorkSessionController::class, 'resume']);
    Route::post('/close', [WorkSessionController::class, 'close']);
});

Route::middleware(['auth:sanctum', 'role:secretary,admin', 'fiscal.active'])->group(function () {
    // Dashboard Secrétariat (Ventes du jour, encaissements, commandes en attente)
    Route::get('/dashboard', [DashboardController::class, 'index']);

    // Gestion Clientèle (Recherche rapide, création au guichet)
    Route::get('/customers', [CustomerController::class, 'index']);
    Route::post('/customers', [CustomerController::class, 'store']);
    Route::get('/customers/{customer}', [CustomerController::class, 'show']);
    Route::put('/customers/{customer}', [CustomerController::class, 'update']);
    Route::delete('/customers/{customer}', [CustomerController::class, 'destroy']);
    Route::patch('/customers/{customer}/restore', [CustomerController::class, 'restore']);
    Route::delete('/customers/{customer}/permanent', [CustomerController::class, 'forceDestroy']);

    // Catalogue Produits & Prestations Imprimerie
    Route::get('/products', [ProductController::class, 'index']);

    // Commandes & Ventes Guichet (POS style Aronium)
    Route::get('/orders', [OrderController::class, 'index']);
    Route::patch('/orders/{order}/status', [OrderController::class, 'updateStatus']);

    // Devis & Demandes de devis
    Route::get('/inquiries', [InquiryController::class, 'index']);
    Route::post('/inquiries', [InquiryController::class, 'store']);
    Route::post('/inquiries/{inquiry}/convert', [InquiryController::class, 'convertToOrder']);
});

Route::middleware(['auth:sanctum', 'role:secretary', 'fiscal.active', 'work.session'])->group(function () {
    Route::post('/orders/preview', [OrderController::class, 'preview']);
    Route::post('/orders', [OrderController::class, 'store']);
    Route::post('/orders/hold', [OrderController::class, 'hold']);
    Route::post('/orders/{order}/resume', [OrderController::class, 'resume']);
    Route::put('/orders/{order}/draft', [OrderController::class, 'updateDraft']);
    Route::post('/orders/{order}/payments', [OrderController::class, 'addPayment']);
});

Route::middleware(['auth:sanctum', 'role:secretary'])->group(function () {
    Route::get('/session/{session}/orders', [WorkSessionController::class, 'orders']);
});

Route::middleware(['auth:sanctum', 'role:secretary,admin'])->group(function () {
    // Closed-session sales remain readable to administrators without POS access.
    Route::get('/orders/{order}', [OrderController::class, 'show']);
});

Route::middleware(['auth:sanctum', 'role:secretary'])->group(function () {
    Route::put('/orders/{order}', [OrderController::class, 'updateSale']);
    Route::post('/orders/{order}/cancel', [OrderController::class, 'cancel']);
    Route::get('/orders/{order}/receipt', [ReceiptController::class, 'show']);
});
