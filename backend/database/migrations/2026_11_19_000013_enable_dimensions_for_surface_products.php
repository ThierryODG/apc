<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::table('products')
            ->whereIn('code', ['BACHE-EXT-M2', 'VINYLE-AUTO'])
            ->update([
                'allow_dimensions' => true,
                'length_field' => true,
                'width_field' => true,
                'length_label' => 'Longueur (m)',
                'width_label' => 'Largeur (m)',
            ]);
    }

    public function down(): void
    {
        DB::table('products')
            ->whereIn('code', ['BACHE-EXT-M2', 'VINYLE-AUTO'])
            ->update([
                'allow_dimensions' => false,
                'length_field' => false,
                'width_field' => false,
            ]);
    }
};
