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
            $table->foreignId('work_session_id')
                ->nullable()
                ->after('user_id')
                ->constrained('work_sessions')
                ->nullOnDelete();
            $table->decimal('refunded_amount', 12, 2)->default(0);
            $table->text('cancellation_reason')->nullable();
            $table->timestamp('cancelled_at')->nullable();
            $table->foreignId('cancelled_by_user_id')
                ->nullable()
                ->constrained('users')
                ->nullOnDelete();

            $table->index(['work_session_id', 'order_date']);
        });

        DB::table('work_sessions')
            ->whereNotNull('ended_at')
            ->orderBy('id')
            ->chunkById(100, function ($sessions) {
                foreach ($sessions as $session) {
                    DB::table('orders')
                        ->whereNull('work_session_id')
                        ->where('user_id', $session->user_id)
                        ->whereBetween('order_date', [$session->started_at, $session->ended_at])
                        ->update(['work_session_id' => $session->id]);
                }
            });
    }

    public function down(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            $table->dropIndex(['work_session_id', 'order_date']);
            $table->dropConstrainedForeignId('cancelled_by_user_id');
            $table->dropConstrainedForeignId('work_session_id');
            $table->dropColumn([
                'refunded_amount',
                'cancellation_reason',
                'cancelled_at',
            ]);
        });
    }
};
