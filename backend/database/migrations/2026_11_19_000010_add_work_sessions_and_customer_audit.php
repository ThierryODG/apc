<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // MySQL commits each DDL statement, so these guards allow a failed migration to resume.
        if (! Schema::hasColumn('users', 'service_end_time')) {
            Schema::table('users', function (Blueprint $table) {
                $table->time('service_end_time')->default('18:00:00');
            });
        }

        $addCustomerType = ! Schema::hasColumn('customers', 'customer_type');
        $addCustomerCreator = ! Schema::hasColumn('customers', 'created_by_user_id');
        if ($addCustomerType || $addCustomerCreator) {
            Schema::table('customers', function (Blueprint $table) use ($addCustomerType, $addCustomerCreator) {
                if ($addCustomerType) {
                    $table->string('customer_type', 30)->default('entreprise');
                }
                if ($addCustomerCreator) {
                    $table->foreignId('created_by_user_id')->nullable()->constrained('users')->nullOnDelete();
                }
            });
        }

        if (! Schema::hasColumn('inquiries', 'product_id')) {
            Schema::table('inquiries', function (Blueprint $table) {
                $table->foreignId('product_id')->nullable()->constrained('products')->nullOnDelete();
            });
        }

        if (! Schema::hasColumn('orders', 'order_discount_amount')) {
            Schema::table('orders', function (Blueprint $table) {
                $table->decimal('order_discount_amount', 12, 2)->default(0);
            });
        }

        DB::table('orders')->orderBy('id')->chunkById(100, function ($orders) {
            foreach ($orders as $order) {
                $lineDiscounts = (float) DB::table('order_items')
                    ->where('order_id', $order->id)
                    ->sum('discount_amount');

                DB::table('orders')
                    ->where('id', $order->id)
                    ->update([
                        'order_discount_amount' => max(
                            0,
                            (float) $order->discount_amount - $lineDiscounts,
                        ),
                    ]);
            }
        });

        Schema::create('work_sessions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->dateTime('started_at');
            $table->dateTime('last_activity_at');
            $table->dateTime('ended_at')->nullable();
            $table->string('closure_type', 20)->nullable();
            $table->timestamps();

            $table->index(['user_id', 'ended_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('work_sessions');

        Schema::table('customers', function (Blueprint $table) {
            $table->dropConstrainedForeignId('created_by_user_id');
            $table->dropColumn('customer_type');
        });

        Schema::table('inquiries', function (Blueprint $table) {
            $table->dropConstrainedForeignId('product_id');
        });

        Schema::table('orders', function (Blueprint $table) {
            $table->dropColumn('order_discount_amount');
        });

        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn('service_end_time');
        });
    }
};
