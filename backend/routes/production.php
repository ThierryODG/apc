<?php

use App\Http\Controllers\Production\OrderController;
use Illuminate\Support\Facades\Route;

Route::middleware(['auth:sanctum', 'role:production,admin', 'fiscal.active'])
    ->group(function () {
        Route::get('/orders', [OrderController::class, 'index']);
        Route::get('/orders/{order}', [OrderController::class, 'show']);
        Route::patch('/orders/{order}/archive', [OrderController::class, 'archive']);
        Route::patch('/orders/{order}/workflow', [OrderController::class, 'updateWorkflow']);
    });
