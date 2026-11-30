<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('roles', function (Blueprint $table) {
            $table->id();
            $table->string('slug', 30)->unique();
            $table->string('name', 80);
            $table->json('permissions');
            $table->boolean('is_system')->default(false);
            $table->timestamps();
        });

        $now = now();
        DB::table('roles')->insert([
            ['slug' => 'admin', 'name' => 'Administrateur', 'permissions' => '{}', 'is_system' => true, 'created_at' => $now, 'updated_at' => $now],
            ['slug' => 'secretary', 'name' => 'Secrétaire', 'permissions' => '{}', 'is_system' => true, 'created_at' => $now, 'updated_at' => $now],
            ['slug' => 'accounting', 'name' => 'Comptabilité', 'permissions' => '{}', 'is_system' => true, 'created_at' => $now, 'updated_at' => $now],
        ]);
    }

    public function down(): void
    {
        Schema::dropIfExists('roles');
    }
};
