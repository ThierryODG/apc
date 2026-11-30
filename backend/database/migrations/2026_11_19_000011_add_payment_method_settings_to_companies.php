<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('companies', function (Blueprint $table) {
            $table->json('payment_methods')->nullable();
        });

        DB::table('companies')
            ->whereNull('payment_methods')
            ->update([
                'payment_methods' => json_encode([
                    'cash' => false,
                    'mobile_money' => true,
                    'card' => true,
                    'bank_transfer' => true,
                    'check' => true,
                    'credit' => true,
                ]),
            ]);
    }

    public function down(): void
    {
        Schema::table('companies', function (Blueprint $table) {
            $table->dropColumn('payment_methods');
        });
    }
};
