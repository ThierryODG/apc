<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

class User extends Authenticatable
{
    use HasApiTokens, HasFactory, Notifiable;

    /**
     * The attributes that are mass assignable.
     *
     * @var list<string>
     */
    protected $fillable = [
        'name',
        'email',
        'password',
        'role', // Built-in and administrator-created role slugs.
        'phone',
        'service_end_time',
        'is_active',
    ];

    /**
     * The attributes that should be hidden for serialization.
     *
     * @var list<string>
     */
    protected $hidden = [
        'password',
        'remember_token',
    ];

    protected $appends = ['role_name'];

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'is_active' => 'boolean',
        ];
    }

    public function isAdmin(): bool
    {
        return $this->role === 'admin';
    }

    public function isSecretary(): bool
    {
        return $this->role === 'secretary';
    }

    public function isAccounting(): bool
    {
        return $this->role === 'accounting';
    }

    public function customRole(): BelongsTo
    {
        return $this->belongsTo(Role::class, 'role', 'slug');
    }

    public function hasPermission(string $module, string $action = 'view'): bool
    {
        if (! in_array($action, ['view', 'manage'], true)) {
            return false;
        }

        $permissions = $this->customRole?->permissions ?? [];

        return (bool) ($permissions[$module][$action] ?? false)
            || ($action === 'view' && (bool) ($permissions[$module]['manage'] ?? false));
    }

    public function getRoleNameAttribute(): string
    {
        return $this->customRole?->name ?? match ($this->role) {
            'admin' => 'Administrateur',
            'secretary' => 'Secrétaire',
            'accounting' => 'Comptabilité',
            default => is_string($this->role) && trim($this->role) !== ''
                ? $this->role
                : 'Rôle non défini',
        };
    }

    public function orders()
    {
        return $this->hasMany(Order::class);
    }

    public function payments()
    {
        return $this->hasMany(Payment::class);
    }

    public function workSessions()
    {
        return $this->hasMany(WorkSession::class);
    }

    public function createdCustomers()
    {
        return $this->hasMany(Customer::class, 'created_by_user_id');
    }
}
