<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Order extends Model
{
    use HasFactory;

    protected $fillable = [
        'fiscal_year_id',
        'order_number',
        'customer_id',
        'user_id',
        'work_session_id',
        'order_date',
        'status', // draft, confirmed, in_production, ready, delivered, cancelled
        'subtotal',
        'tax_amount',
        'discount_amount',
        'order_discount_amount',
        'total_amount',
        'paid_amount',
        'due_amount',
        'payment_status', // unpaid, partial, paid
        'refunded_amount',
        'cancellation_reason',
        'cancelled_at',
        'cancelled_by_user_id',
        'notes',
        'production_status',
        'production_assigned_to_user_id',
        'production_assigned_at',
        'production_archived_at',
    ];

    protected function casts(): array
    {
        return [
            'order_date' => 'datetime',
            'subtotal' => 'decimal:2',
            'tax_amount' => 'decimal:2',
            'discount_amount' => 'decimal:2',
            'order_discount_amount' => 'decimal:2',
            'total_amount' => 'decimal:2',
            'paid_amount' => 'decimal:2',
            'due_amount' => 'decimal:2',
            'refunded_amount' => 'decimal:2',
            'cancelled_at' => 'datetime',
            'production_assigned_at' => 'datetime',
            'production_archived_at' => 'datetime',
        ];
    }

    public function fiscalYear(): BelongsTo
    {
        return $this->belongsTo(FiscalYear::class);
    }

    public function customer(): BelongsTo
    {
        return $this->belongsTo(Customer::class);
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function workSession(): BelongsTo
    {
        return $this->belongsTo(WorkSession::class);
    }

    public function items(): HasMany
    {
        return $this->hasMany(OrderItem::class);
    }

    public function payments(): HasMany
    {
        return $this->hasMany(Payment::class);
    }

    public function productionAssignee(): BelongsTo
    {
        return $this->belongsTo(User::class, 'production_assigned_to_user_id');
    }

    public function productionUpdates(): HasMany
    {
        return $this->hasMany(OrderProductionUpdate::class);
    }

    /**
     * Recalcule les totaux et le statut de paiement suite à un versement.
     */
    public function refreshPaymentStatus(): void
    {
        if ($this->status === 'cancelled') {
            $this->update([
                'paid_amount' => 0,
                'due_amount' => 0,
                'payment_status' => 'cancelled',
            ]);

            return;
        }

        $totalPaid = max(
            0,
            (float) $this->payments()->sum('amount') - (float) $this->refunded_amount,
        );
        $total = (float) $this->total_amount;
        $due = max(0, $total - $totalPaid);

        $status = 'unpaid';
        if ($totalPaid >= $total && $total > 0) {
            $status = 'paid';
        } elseif ($totalPaid > 0) {
            $status = 'partial';
        }

        $this->update([
            'paid_amount' => $totalPaid,
            'due_amount' => $due,
            'payment_status' => $status,
        ]);
    }
}
