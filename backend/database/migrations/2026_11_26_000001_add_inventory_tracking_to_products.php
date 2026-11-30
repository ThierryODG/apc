<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('products', function (Blueprint $table) {
            $table->boolean('track_stock')->default(false);
            $table->decimal('stock_quantity', 12, 2)->default(0);
            $table->index(['track_stock', 'category_id']);
        });
    }

    public function down(): void
    {
        Schema::table('products', function (Blueprint $table) {
            $table->dropIndex(['track_stock', 'category_id']);
            $table->dropColumn(['track_stock', 'stock_quantity']);
        });
    }
};
