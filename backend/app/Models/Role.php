<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Role extends Model
{
    protected $fillable = [
        'slug',
        'name',
        'permissions',
        'is_system',
    ];

    protected function casts(): array
    {
        return [
            'permissions' => 'array',
            'is_system' => 'boolean',
        ];
    }

    public function getRouteKeyName(): string
    {
        return 'slug';
    }

    public static function modules(): array
    {
        return [
            'dashboard' => 'Tableau de bord',
            'sales' => 'Ventes',
            'reports' => 'Rapports',
            'catalog' => 'Catalogue',
            'stock' => 'Stocks',
            'customers' => 'Clients',
            'accounting' => 'Comptabilité',
            'company' => 'Entreprise',
            'fiscal_years' => 'Exercices fiscaux',
            'settings' => 'Paramètres',
            'production' => 'Production / Atelier',
        ];
    }

    public function users(): HasMany
    {
        return $this->hasMany(User::class, 'role', 'slug');
    }
}
