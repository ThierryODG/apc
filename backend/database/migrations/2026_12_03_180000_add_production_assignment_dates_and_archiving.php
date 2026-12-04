<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            $table->timestamp('production_assigned_at')->nullable();
            $table->timestamp('production_archived_at')->nullable();
        });

        DB::table('orders')
            ->whereNotNull('production_assigned_to_user_id')
            ->update([
                'production_assigned_at' => DB::raw(
                    'COALESCE((SELECT MIN(created_at) FROM order_production_updates '
                    .'WHERE order_production_updates.order_id = orders.id), orders.order_date, orders.updated_at)',
                ),
            ]);
    }

    public function down(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            $table->dropColumn([
                'production_assigned_at',
                'production_archived_at',
            ]);
        });
    }
};
