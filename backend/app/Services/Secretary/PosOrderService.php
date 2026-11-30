<?php

namespace App\Services\Secretary;

use App\Models\CashFlow;
use App\Models\FiscalYear;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\Payment;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class PosOrderService
{
    public function previewOrder(array $data): array
    {
        $calculation = $this->calculateOrderAmounts($data);

        return [
            'subtotal' => $calculation['subtotal'],
            'tax_amount' => $calculation['tax_amount'],
            'discount_amount' => $calculation['discount_amount'],
            'order_discount_amount' => $calculation['order_discount_amount'],
            'total_amount' => $calculation['total_amount'],
            'change_returned' => $calculation['change_returned'],
            'items' => $calculation['items'],
        ];
    }

    /**
     * Crée une commande / ticket de caisse style Aronium.
     */
    public function createOrder(array $data, User $user, FiscalYear $fiscalYear, string $status = 'confirmed'): Order
    {
        return DB::transaction(function () use ($data, $user, $fiscalYear, $status) {
            $calculation = $this->calculateOrderAmounts($data);

            // Génération du numéro séquentiel annuel de ticket/commande
            $yearCode = $fiscalYear->code;
            $count = Order::where('fiscal_year_id', $fiscalYear->id)->count() + 1;
            $orderNumber = sprintf('TKT-%s-%05d', str_replace(['/', ' '], '-', $yearCode), $count);

            $order = Order::create([
                'fiscal_year_id' => $fiscalYear->id,
                'order_number' => $orderNumber,
                'customer_id' => $data['customer_id'] ?? null,
                'user_id' => $user->id,
                'work_session_id' => $user->workSessions()
                    ->whereNull('ended_at')
                    ->latest('started_at')
                    ->value('id'),
                'order_date' => $data['order_date'] ?? Carbon::now(),
                'status' => $status,
                'subtotal' => $calculation['subtotal'],
                'tax_amount' => $calculation['tax_amount'],
                'discount_amount' => $calculation['discount_amount'],
                'order_discount_amount' => $calculation['order_discount_amount'],
                'total_amount' => $calculation['total_amount'],
                'paid_amount' => 0,
                'due_amount' => $calculation['total_amount'],
                'payment_status' => 'unpaid',
                'notes' => $data['notes'] ?? null,
            ]);

            foreach ($calculation['items'] as $item) {
                OrderItem::create(['order_id' => $order->id] + $item);
            }

            // Traitement de l'encaissement immédiat au guichet (si renseigné)
            if (! empty($data['payment']) && (float) $data['payment']['amount'] > 0) {
                $payAmount = (float) $data['payment']['amount'];
                $received = isset($data['payment']['amount_received']) ? (float) $data['payment']['amount_received'] : $payAmount;

                if ($status === 'draft') {
                    throw ValidationException::withMessages([
                        'payment' => 'Une vente mise en attente ne peut pas être encaissée.',
                    ]);
                }

                if ($payAmount > $calculation['total_amount'] || $received < $payAmount) {
                    throw ValidationException::withMessages([
                        'payment.amount' => 'Le montant reçu doit couvrir le paiement et le paiement ne peut pas dépasser le solde.',
                    ]);
                }

                $change = $calculation['change_returned'];

                $payCount = Payment::where('fiscal_year_id', $fiscalYear->id)->count() + 1;
                $receiptNumber = sprintf('REC-%s-%05d', str_replace(['/', ' '], '-', $yearCode), $payCount);

                $payment = Payment::create([
                    'fiscal_year_id' => $fiscalYear->id,
                    'order_id' => $order->id,
                    'user_id' => $user->id,
                    'receipt_number' => $receiptNumber,
                    'payment_method' => $data['payment']['method'] ?? 'cash',
                    'amount' => $payAmount,
                    'amount_received' => $received,
                    'change_returned' => $change,
                    'payment_date' => Carbon::now(),
                    'reference_note' => $data['payment']['reference_note'] ?? null,
                ]);

                // Enregistrement automatique du flux de trésorerie (CashFlow)
                CashFlow::create([
                    'fiscal_year_id' => $fiscalYear->id,
                    'user_id' => $user->id,
                    'flow_type' => 'in',
                    'category' => 'vente_comptoir',
                    'amount' => $payAmount,
                    'payment_method' => $payment->payment_method,
                    'reference_type' => 'order',
                    'reference_id' => $order->id,
                    'description' => "Règlement ticket {$order->order_number} ({$payment->receipt_number})",
                    'flow_date' => Carbon::now(),
                ]);

                $order->refreshPaymentStatus();
            }

            return $order->load(['customer', 'items', 'payments']);
        });
    }

    public function updateDraft(Order $order, array $data): Order
    {
        return DB::transaction(function () use ($order, $data) {
            $order = Order::query()->lockForUpdate()->findOrFail($order->id);

            if ($order->status !== 'draft') {
                throw ValidationException::withMessages([
                    'order' => 'Seules les ventes en attente peuvent être modifiées.',
                ]);
            }

            $calculation = $this->calculateOrderAmounts($data);

            $order->update([
                'customer_id' => $data['customer_id'] ?? null,
                'subtotal' => $calculation['subtotal'],
                'tax_amount' => $calculation['tax_amount'],
                'discount_amount' => $calculation['discount_amount'],
                'total_amount' => $calculation['total_amount'],
                'due_amount' => $calculation['total_amount'],
                'notes' => $data['notes'] ?? $order->notes,
            ]);

            $order->items()->delete();
            foreach ($calculation['items'] as $item) {
                OrderItem::create(['order_id' => $order->id] + $item);
            }

            return $order->load(['customer', 'items', 'payments']);
        });
    }

    public function updateSale(Order $order, array $data, User $user): Order
    {
        return DB::transaction(function () use ($order, $data, $user) {
            $order = Order::query()->lockForUpdate()->findOrFail($order->id);

            if (in_array($order->status, ['draft', 'cancelled'], true)) {
                throw ValidationException::withMessages([
                    'order' => 'Seules les ventes confirmées peuvent être modifiées.',
                ]);
            }

            $calculation = $this->calculateOrderAmounts($data);
            $netPaid = max(
                0,
                (float) $order->payments()->sum('amount') - (float) $order->refunded_amount,
            );
            $refundDifference = round($netPaid - $calculation['total_amount'], 2);

            if ($refundDifference > 0) {
                $this->recordRefund(
                    $order,
                    $refundDifference,
                    $user,
                    'Remboursement de la différence après modification',
                );
            }

            $order->update([
                'customer_id' => $data['customer_id'] ?? null,
                'subtotal' => $calculation['subtotal'],
                'tax_amount' => $calculation['tax_amount'],
                'discount_amount' => $calculation['discount_amount'],
                'order_discount_amount' => $calculation['order_discount_amount'],
                'total_amount' => $calculation['total_amount'],
                'notes' => $data['notes'] ?? null,
            ]);

            $order->items()->delete();
            foreach ($calculation['items'] as $item) {
                OrderItem::create(['order_id' => $order->id] + $item);
            }

            $order->refreshPaymentStatus();

            return $order->fresh(['customer', 'user', 'items.product', 'payments']);
        });
    }

    public function cancelSale(Order $order, User $user, ?string $reason = null): Order
    {
        return DB::transaction(function () use ($order, $user, $reason) {
            $order = Order::query()->lockForUpdate()->findOrFail($order->id);

            if ($order->status === 'cancelled') {
                throw ValidationException::withMessages([
                    'order' => 'Cette vente est déjà annulée.',
                ]);
            }

            $netPaid = max(
                0,
                (float) $order->payments()->sum('amount') - (float) $order->refunded_amount,
            );

            if ($netPaid > 0) {
                $this->recordRefund(
                    $order,
                    $netPaid,
                    $user,
                    'Remboursement lors de l’annulation',
                );
            }

            $order->update([
                'status' => 'cancelled',
                'cancellation_reason' => $reason,
                'cancelled_at' => Carbon::now(),
                'cancelled_by_user_id' => $user->id,
            ]);
            $order->refreshPaymentStatus();

            return $order->fresh(['customer', 'user', 'items.product', 'payments']);
        });
    }

    private function recordRefund(
        Order $order,
        float $amount,
        User $user,
        string $description,
    ): void {
        $remainingCents = (int) round($amount * 100);
        $paidByMethod = $order->payments()
            ->orderByDesc('payment_date')
            ->orderByDesc('id')
            ->get()
            ->groupBy('payment_method')
            ->map(fn ($payments) => (int) round((float) $payments->sum('amount') * 100));
        $refundedByMethod = CashFlow::query()
            ->where('reference_type', 'order')
            ->where('reference_id', $order->id)
            ->where('flow_type', 'out')
            ->where('category', 'vente_remboursement')
            ->get()
            ->groupBy('payment_method')
            ->map(fn ($flows) => (int) round((float) $flows->sum('amount') * 100));

        foreach ($order->payments()->orderByDesc('payment_date')->orderByDesc('id')->pluck('payment_method')->unique() as $method) {
            $availableCents = max(
                0,
                ($paidByMethod[$method] ?? 0) - ($refundedByMethod[$method] ?? 0),
            );
            $refundCents = min($remainingCents, $availableCents);

            if ($refundCents === 0) {
                continue;
            }

            CashFlow::create([
                'fiscal_year_id' => FiscalYear::active()?->id ?? $order->fiscal_year_id,
                'user_id' => $user->id,
                'flow_type' => 'out',
                'category' => 'vente_remboursement',
                'amount' => $refundCents / 100,
                'payment_method' => $method,
                'reference_type' => 'order',
                'reference_id' => $order->id,
                'description' => "{$description} - ticket {$order->order_number}",
                'flow_date' => Carbon::now(),
            ]);
            $remainingCents -= $refundCents;
        }

        if ($remainingCents > 0) {
            throw ValidationException::withMessages([
                'order' => 'Le montant à rembourser dépasse le montant net encaissé.',
            ]);
        }

        $order->increment('refunded_amount', $amount);
    }

    private function calculateOrderAmounts(array $data): array
    {
        $items = [];
        $subtotal = 0;
        $taxAmount = 0;
        $lineDiscounts = 0;

        foreach ($data['items'] as $itemData) {
            $quantity = (float) $itemData['quantity'];
            $length = isset($itemData['length']) ? (float) $itemData['length'] : null;
            $width = isset($itemData['width']) ? (float) $itemData['width'] : null;
            $surface = isset($itemData['surface_area']) ? (float) $itemData['surface_area'] : null;

            if ($surface === null && $length !== null && $width !== null) {
                $surface = $length * $width;
            }
            if ($length !== null && $width !== null) {
                $quantity = $surface;
            }

            $unitPrice = (float) $itemData['unit_price'];
            $discount = (float) ($itemData['discount_amount'] ?? 0);
            $taxRate = (float) ($itemData['tax_rate'] ?? 0);
            $lineSubtotal = max(0, ($quantity * $unitPrice) - $discount);
            $lineTax = $lineSubtotal * ($taxRate / 100);

            $items[] = [
                'product_id' => $itemData['product_id'] ?? null,
                'designation' => $itemData['designation'],
                'unit' => $itemData['unit'] ?? 'unité',
                'quantity' => $quantity,
                'length' => $length,
                'width' => $width,
                'surface_area' => $surface,
                'unit_price' => $unitPrice,
                'tax_rate' => $taxRate,
                'discount_amount' => $discount,
                'subtotal' => $lineSubtotal,
                'total' => $lineSubtotal + $lineTax,
                'notes' => $itemData['notes'] ?? null,
            ];

            $subtotal += $lineSubtotal;
            $taxAmount += $lineTax;
            $lineDiscounts += $discount;
        }

        $grossTotal = $subtotal + $taxAmount;
        $orderDiscount = (float) ($data['discount_amount'] ?? 0);
        if ($orderDiscount > $grossTotal) {
            throw ValidationException::withMessages([
                'discount_amount' => 'La remise ne peut pas dépasser le montant du ticket.',
            ]);
        }

        $total = $grossTotal - $orderDiscount;
        $payment = $data['payment'] ?? [];
        $paymentAmount = (float) ($payment['amount'] ?? 0);
        $amountReceived = (float) ($payment['amount_received'] ?? $paymentAmount);

        if ($paymentAmount > $total || ($paymentAmount > 0 && $amountReceived < $paymentAmount)) {
            throw ValidationException::withMessages([
                'payment.amount' => 'Le montant reçu doit couvrir le paiement et le paiement ne peut pas dépasser le solde.',
            ]);
        }

        return [
            'items' => $items,
            'subtotal' => $subtotal,
            'tax_amount' => $taxAmount,
            'discount_amount' => $lineDiscounts + $orderDiscount,
            'order_discount_amount' => $orderDiscount,
            'total_amount' => $total,
            'change_returned' => max(0, $amountReceived - $paymentAmount),
        ];
    }

    /**
     * Ajoute un versement sur une commande existante.
     */
    public function recordPayment(Order $order, array $data, User $user, FiscalYear $fiscalYear): Payment
    {
        return DB::transaction(function () use ($order, $data, $user, $fiscalYear) {
            $order = Order::query()->lockForUpdate()->findOrFail($order->id);

            if ($order->status === 'cancelled') {
                throw ValidationException::withMessages([
                    'order' => 'Une vente annulée ne peut pas recevoir de paiement.',
                ]);
            }

            $payAmount = (float) $data['amount'];
            $received = isset($data['amount_received']) ? (float) $data['amount_received'] : $payAmount;

            if ($payAmount > (float) $order->due_amount || $received < $payAmount) {
                throw ValidationException::withMessages([
                    'amount' => 'Le paiement doit être couvert par le montant reçu et ne peut pas dépasser le solde restant.',
                ]);
            }

            $change = max(0, $received - $payAmount);

            $yearCode = $fiscalYear->code;
            $payCount = Payment::where('fiscal_year_id', $fiscalYear->id)->count() + 1;
            $receiptNumber = sprintf('REC-%s-%05d', str_replace(['/', ' '], '-', $yearCode), $payCount);

            $payment = Payment::create([
                'fiscal_year_id' => $fiscalYear->id,
                'order_id' => $order->id,
                'user_id' => $user->id,
                'receipt_number' => $receiptNumber,
                'payment_method' => $data['payment_method'],
                'amount' => $payAmount,
                'amount_received' => $received,
                'change_returned' => $change,
                'payment_date' => Carbon::now(),
                'reference_note' => $data['reference_note'] ?? null,
                'notes' => $data['notes'] ?? null,
            ]);

            CashFlow::create([
                'fiscal_year_id' => $fiscalYear->id,
                'user_id' => $user->id,
                'flow_type' => 'in',
                'category' => 'reglement_client',
                'amount' => $payAmount,
                'payment_method' => $data['payment_method'],
                'reference_type' => 'order',
                'reference_id' => $order->id,
                'description' => "Versement sur ticket {$order->order_number} ({$payment->receipt_number})",
                'flow_date' => Carbon::now(),
            ]);

            $order->refreshPaymentStatus();
            if ($order->status === 'draft') {
                $order->update(['status' => 'confirmed']);
            }

            return $payment;
        });
    }
}
