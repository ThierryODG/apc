<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Product;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class StockController extends Controller
{
    public function updateProduct(Request $request, Product $product): JsonResponse
    {
        $data = $request->validate([
            'track_stock' => ['sometimes', 'required', 'boolean'],
            'stock_quantity' => ['sometimes', 'required', 'numeric', 'min:0'],
        ]);

        if ($data === []) {
            return response()->json([
                'success' => false,
                'message' => 'Aucune donnée de stock à enregistrer.',
            ], 422);
        }

        $product->update($data);

        return response()->json([
            'success' => true,
            'message' => 'Le stock du produit a été mis à jour.',
            'product' => $product->fresh('category'),
        ]);
    }
}
