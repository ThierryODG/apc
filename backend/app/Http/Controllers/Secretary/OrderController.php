<?php

namespace App\Http\Controllers\Secretary;

use App\Http\Controllers\Controller;
use App\Http\Requests\Secretary\StoreOrderRequest;
use App\Http\Requests\Secretary\StorePaymentRequest;
use App\Models\Order;
use App\Services\Secretary\PosOrderService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class OrderController extends Controller
{
    public function __construct(
        protected PosOrderService $posService
    ) {}

    public function index(Request $request): JsonResponse
    {
        $fiscalYear = $request->attributes->get('active_fiscal_year');

        $query = Order::query()
            ->where('fiscal_year_id', $fiscalYear->id)
            ->with(['customer:id,name,phone,code', 'user:id,name'])
            ->orderByDesc('order_date');

        if ($status = $request->input('status')) {
            $query->where('status', $status);
        }

        if ($paymentStatus = $request->input('payment_status')) {
            $query->where('payment_status', $paymentStatus);
        }

        if ($search = $request->input('search')) {
            $query->where(function ($q) use ($search) {
                $q->where('order_number', 'like', "%{$search}%")
                    ->orWhereHas('customer', fn ($c) => $c->where('name', 'like', "%{$search}%")->orWhere('phone', 'like', "%{$search}%"));
            });
        }

        $orders = $query->paginate($request->input('per_page', 20));

        return response()->json([
            'success' => true,
            'orders' => $orders,
        ]);
    }

    public function store(StoreOrderRequest $request): JsonResponse
    {
        $fiscalYear = $request->attributes->get('active_fiscal_year');
        $user = $request->user();

        $order = $this->posService->createOrder($request->validated(), $user, $fiscalYear);

        return response()->json([
            'success' => true,
            'message' => "Ticket {$order->order_number} enregistré avec succès.",
            'order' => $order,
        ], 201);
    }

    public function preview(StoreOrderRequest $request): JsonResponse
    {
        return response()->json([
            'success' => true,
            'totals' => $this->posService->previewOrder($request->validated()),
        ]);
    }

    public function hold(StoreOrderRequest $request): JsonResponse
    {
        if ($request->filled('payment')) {
            throw ValidationException::withMessages([
                'payment' => 'Une vente mise en attente ne peut pas être encaissée.',
            ]);
        }

        $fiscalYear = $request->attributes->get('active_fiscal_year');
        $order = $this->posService->createOrder($request->validated(), $request->user(), $fiscalYear, 'draft');

        return response()->json([
            'success' => true,
            'message' => "Ticket {$order->order_number} mis en attente.",
            'order' => $order,
        ], 201);
    }

    public function resume(Order $order): JsonResponse
    {
        if ($order->status !== 'draft') {
            throw ValidationException::withMessages([
                'order' => 'Seules les ventes en attente peuvent être reprises.',
            ]);
        }

        return response()->json([
            'success' => true,
            'order' => $order->fresh(['customer', 'items.product', 'payments']),
        ]);
    }

    public function updateDraft(StoreOrderRequest $request, Order $order): JsonResponse
    {
        if ($request->filled('payment')) {
            throw ValidationException::withMessages([
                'payment' => 'Une vente en attente ne peut pas être modifiée et encaissée dans la même action.',
            ]);
        }

        return response()->json([
            'success' => true,
            'order' => $this->posService->updateDraft($order, $request->validated()),
        ]);
    }

    public function show(Order $order): JsonResponse
    {
        $order->load(['customer', 'user', 'items.product', 'payments']);

        return response()->json([
            'success' => true,
            'order' => $order,
        ]);
    }

    public function updateSale(StoreOrderRequest $request, Order $order): JsonResponse
    {
        if ($request->filled('payment')) {
            throw ValidationException::withMessages([
                'payment' => 'Le règlement ne peut pas être modifié dans la même action que la vente.',
            ]);
        }

        $updatedOrder = $this->posService->updateSale(
            $order,
            $request->validated(),
            $request->user(),
        );

        return response()->json([
            'success' => true,
            'message' => "Vente {$updatedOrder->order_number} mise à jour.",
            'order' => $updatedOrder,
        ]);
    }

    public function cancel(Request $request, Order $order): JsonResponse
    {
        $data = $request->validate([
            'reason' => ['nullable', 'string', 'max:5000'],
        ]);
        $cancelledOrder = $this->posService->cancelSale(
            $order,
            $request->user(),
            $data['reason'] ?? null,
        );

        $message = "Vente {$cancelledOrder->order_number} annulée.";
        if ((float) $cancelledOrder->refunded_amount > 0) {
            $message .= ' Le remboursement a été enregistré en comptabilité.';
        }

        return response()->json([
            'success' => true,
            'message' => $message,
            'order' => $cancelledOrder,
        ]);
    }

    public function addPayment(StorePaymentRequest $request, Order $order): JsonResponse
    {
        $fiscalYear = $request->attributes->get('active_fiscal_year');
        $user = $request->user();

        $payment = $this->posService->recordPayment($order, $request->validated(), $user, $fiscalYear);

        return response()->json([
            'success' => true,
            'message' => "Règlement de {$payment->amount} FCFA enregistré avec succès sur le ticket {$order->order_number}.",
            'payment' => $payment,
            'order' => $order->fresh(['payments']),
        ]);
    }

    public function updateStatus(Request $request, Order $order): JsonResponse
    {
        $data = $request->validate([
            'status' => ['required', 'string', 'in:draft,confirmed,in_production,ready,delivered,cancelled'],
            'reason' => ['nullable', 'string', 'max:5000'],
        ]);

        if ($data['status'] === 'cancelled') {
            $order = $this->posService->cancelSale(
                $order,
                $request->user(),
                $data['reason'] ?? null,
            );
        } elseif ($order->status === 'cancelled') {
            throw ValidationException::withMessages([
                'status' => 'Une vente annulée ne peut pas être réactivée.',
            ]);
        } else {
            $order->update(['status' => $data['status']]);
        }

        return response()->json([
            'success' => true,
            'message' => "Statut de la commande {$order->order_number} mis à jour : {$order->status}.",
            'order' => $order,
        ]);
    }
}
