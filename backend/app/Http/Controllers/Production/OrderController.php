<?php

namespace App\Http\Controllers\Production;

use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Models\OrderProductionUpdate;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class OrderController extends Controller
{
    private const ORDER_STATUSES = ['confirmed', 'in_production', 'ready'];

    private const PRODUCTION_STATUSES = ['new', 'in_progress', 'waiting', 'completed'];

    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'status' => ['sometimes', 'string', 'in:all,new,in_progress,waiting,completed'],
            'search' => ['sometimes', 'string', 'max:150'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);
        $yearId = $request->attributes->get('active_fiscal_year')->id;
        $query = $this->availableOrders($yearId)
            ->with(['customer:id,name,phone', 'productionAssignee:id,name'])
            ->withCount(['items', 'productionUpdates'])
            ->orderByDesc('order_date')
            ->orderByDesc('id');

        if (($data['status'] ?? 'all') !== 'all') {
            $query->where('production_status', $data['status']);
        }
        if (! empty($data['search'])) {
            $search = $data['search'];
            $query->where(function (Builder $orders) use ($search) {
                $orders->where('order_number', 'like', "%{$search}%")
                    ->orWhereHas('customer', fn (Builder $customer) => $customer->where('name', 'like', "%{$search}%"))
                    ->orWhereHas('items', fn (Builder $items) => $items->where('designation', 'like', "%{$search}%"));
            });
        }

        $orders = $query->paginate($data['per_page'] ?? 20);
        $orders->setCollection(
            $orders->getCollection()->map(fn (Order $order) => $this->orderSummary($order)),
        );

        $counts = $this->availableOrders($yearId)
            ->selectRaw('production_status, COUNT(*) as count')
            ->groupBy('production_status')
            ->pluck('count', 'production_status');

        return response()->json([
            'success' => true,
            'summary' => collect(self::PRODUCTION_STATUSES)
                ->mapWithKeys(fn (string $status) => [$status => (int) ($counts[$status] ?? 0)]),
            'orders' => $orders,
        ]);
    }

    public function show(Request $request, Order $order): JsonResponse
    {
        $order = $this->findAvailableOrder($request, $order);
        $order->load([
            'customer:id,name,phone,email,address',
            'user:id,name',
            'items.product:id,name,category_id',
            'productionAssignee:id,name',
            'productionUpdates.user:id,name',
        ]);

        return response()->json([
            'success' => true,
            'order' => $this->orderDetails($order),
        ]);
    }

    public function updateWorkflow(Request $request, Order $order): JsonResponse
    {
        $data = $request->validate([
            'status' => ['sometimes', 'required', 'string', 'in:in_progress,waiting,completed'],
            'comment' => ['sometimes', 'nullable', 'string', 'max:5000'],
        ]);
        $comment = trim((string) ($data['comment'] ?? ''));
        if (! isset($data['status']) && $comment === '') {
            throw ValidationException::withMessages([
                'comment' => ['Ajoutez un commentaire ou choisissez une action.'],
            ]);
        }

        $yearId = $request->attributes->get('active_fiscal_year')->id;
        $order = DB::transaction(function () use ($data, $comment, $order, $request, $yearId) {
            $lockedOrder = $this->availableOrders($yearId)
                ->lockForUpdate()
                ->findOrFail($order->id);

            if (
                $lockedOrder->production_assigned_to_user_id !== null
                && $lockedOrder->production_assigned_to_user_id !== $request->user()->id
                && ! $request->user()->isAdmin()
            ) {
                abort(409, 'Cette commande est déjà prise en charge par un autre utilisateur.');
            }
            if ($lockedOrder->status === 'delivered') {
                abort(409, 'Une commande déjà livrée ne peut plus être modifiée.');
            }

            $newStatus = $data['status'] ?? null;
            if (
                $newStatus !== null
                && $lockedOrder->production_status === $newStatus
                && $comment === ''
            ) {
                throw ValidationException::withMessages([
                    'status' => ['Cette commande possède déjà ce statut.'],
                ]);
            }
            if ($newStatus !== null && $lockedOrder->production_status !== $newStatus) {
                $lockedOrder->production_status = $newStatus;
            }
            if ($lockedOrder->production_assigned_to_user_id === null) {
                $lockedOrder->production_assigned_to_user_id = $request->user()->id;
            }
            $lockedOrder->save();

            OrderProductionUpdate::create([
                'order_id' => $lockedOrder->id,
                'user_id' => $request->user()->id,
                'status' => $newStatus,
                'comment' => $comment === '' ? null : $comment,
            ]);

            return $lockedOrder;
        });

        $updatedOrder = $this->findAvailableOrder($request, $order)
            ->load([
                'customer:id,name,phone,email,address',
                'user:id,name',
                'items.product:id,name,category_id',
                'productionAssignee:id,name',
                'productionUpdates.user:id,name',
            ]);

        return response()->json([
            'success' => true,
            'message' => 'Le suivi de production a été mis à jour.',
            'order' => $this->orderDetails($updatedOrder),
        ]);
    }

    private function availableOrders(int $fiscalYearId): Builder
    {
        return Order::query()
            ->where('fiscal_year_id', $fiscalYearId)
            ->where(function (Builder $orders) {
                $orders->whereIn('status', self::ORDER_STATUSES)
                    ->orWhere(function (Builder $deliveredOrders) {
                        $deliveredOrders->where('status', 'delivered')
                            ->where('production_status', 'completed');
                    });
            });
    }

    private function findAvailableOrder(Request $request, Order $order): Order
    {
        return $this->availableOrders(
            $request->attributes->get('active_fiscal_year')->id,
        )->findOrFail($order->id);
    }

    private function orderSummary(Order $order): array
    {
        return [
            'id' => $order->id,
            'order_number' => $order->order_number,
            'order_date' => $order->order_date,
            'status' => $order->status,
            'production_status' => $order->production_status,
            'production_assignee' => $order->productionAssignee,
            'production_updates_count' => $order->production_updates_count,
            'notes' => $order->notes,
            'customer' => $order->customer,
            'items_count' => $order->items_count
                ?? ($order->relationLoaded('items') ? $order->items->count() : 0),
        ];
    }

    private function orderDetails(Order $order): array
    {
        return [
            ...$this->orderSummary($order),
            'created_by' => $order->user?->name,
            'customer' => $order->customer,
            'items' => $order->items->map(fn ($item) => [
                'id' => $item->id,
                'designation' => $item->designation,
                'unit' => $item->unit,
                'quantity' => $item->quantity,
                'length' => $item->length,
                'width' => $item->width,
                'surface_area' => $item->surface_area,
                'notes' => $item->notes,
                'product' => $item->product?->only(['id', 'name']),
            ]),
            'production_updates' => $order->productionUpdates
                ->sortByDesc('created_at')
                ->values()
                ->map(fn (OrderProductionUpdate $update) => [
                    'id' => $update->id,
                    'status' => $update->status,
                    'comment' => $update->comment,
                    'user' => $update->user?->name,
                    'created_at' => $update->created_at,
                ]),
        ];
    }
}
