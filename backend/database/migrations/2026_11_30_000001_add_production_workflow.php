<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        DB::table('roles')->updateOrInsert(
            ['slug' => 'production'],
            [
                'name' => 'Production / Atelier',
                'permissions' => json_encode([
                    'production' => ['view' => true, 'manage' => true],
                ], JSON_THROW_ON_ERROR),
                'is_system' => true,
                'created_at' => now(),
                'updated_at' => now(),
            ],
        );

        Schema::table('orders', function (Blueprint $table) {
            $table->string('production_status', 30)->default('new');
            $table->foreignId('production_assigned_to_user_id')
                ->nullable()
                ->constrained('users')
                ->nullOnDelete();
            $table->index(['fiscal_year_id', 'production_status']);
        });

        DB::table('orders')
            ->where('status', 'in_production')
            ->update(['production_status' => 'in_progress']);
        DB::table('orders')
            ->whereIn('status', ['ready', 'delivered'])
            ->update(['production_status' => 'completed']);

        Schema::create('order_production_updates', function (Blueprint $table) {
            $table->id();
            $table->foreignId('order_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('status', 30)->nullable();
            $table->text('comment')->nullable();
            $table->timestamps();
            $table->index(['order_id', 'created_at']);
        });
    }

    public function down(): void
    {
        if (DB::table('users')->where('role', 'production')->exists()) {
            throw new RuntimeException(
                'Reassign production users before rolling back the production workflow.',
            );
        }

        Schema::dropIfExists('order_production_updates');
        Schema::table('orders', function (Blueprint $table) {
            $table->dropIndex(['fiscal_year_id', 'production_status']);
            $table->dropConstrainedForeignId('production_assigned_to_user_id');
            $table->dropColumn('production_status');
        });

        DB::table('roles')->where('slug', 'production')->delete();
    }
};
