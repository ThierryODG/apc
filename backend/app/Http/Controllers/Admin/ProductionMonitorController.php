<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Models\OrderProductionUpdate;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ProductionMonitorController extends Controller
{
    private const PRODUCTION_STATUSES = ['new', 'in_progress', 'waiting', 'completed'];

    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'status' => ['sometimes', 'string', 'in:all,new,in_progress,waiting,completed'],
            'search' => ['sometimes', 'nullable', 'string', 'max:150'],
            'page' => ['sometimes', 'integer', 'min:1'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);
        $fiscalYearId = $request->attributes->get('active_fiscal_year')->id;
        $baseQuery = $this->productionOrders($fiscalYearId);
        $counts = (clone $baseQuery)
            ->selectRaw('production_status, COUNT(*) as total')
            ->groupBy('production_status')
            ->pluck('total', 'production_status');
        $counts->put(
            'waiting',
            (int) ($counts['waiting'] ?? 0)
                + Order::query()
                    ->where('fiscal_year_id', $fiscalYearId)
                    ->where('status', 'draft')
                    ->count(),
        );

        $status = $data['status'] ?? 'all';
        $query = $this->productionOrders(
            $fiscalYearId,
            $status === 'waiting',
        )
            ->with([
                'customer:id,name',
                'items.product:id,name',
                'productionAssignee:id,name',
                'productionUpdates.user:id,name',
            ])
            ->orderByDesc('order_date')
            ->orderByDesc('id');

        if ($status === 'waiting') {
            $query->where(function (Builder $orders) {
                $orders->where('status', 'draft')
                    ->orWhere('production_status', 'waiting');
            });
        } elseif ($status !== 'all') {
            $query->where('production_status', $status);
        }
        if (! empty($data['search'])) {
            $search = $data['search'];
            $query->where(function (Builder $orders) use ($search) {
                $orders->where('order_number', 'like', "%{$search}%")
                    ->orWhereHas('customer', fn (Builder $customer) => $customer
                        ->where('name', 'like', "%{$search}%"))
                    ->orWhereHas('items', fn (Builder $items) => $items
                        ->where('designation', 'like', "%{$search}%"))
                    ->orWhereHas('items.product', fn (Builder $products) => $products
                        ->where('name', 'like', "%{$search}%"));
            });
        }

        $orders = $query->paginate($data['per_page'] ?? 12);
        $orders->setCollection(
            $orders->getCollection()->map(fn (Order $order) => $this->orderData($order)),
        );

        return response()->json([
            'success' => true,
            'summary' => collect(self::PRODUCTION_STATUSES)->mapWithKeys(
                fn (string $status) => [$status => (int) ($counts[$status] ?? 0)],
            ),
            'orders' => $orders,
        ]);
    }

    private function productionOrders(
        int $fiscalYearId,
        bool $includePendingSales = false,
    ): Builder
    {
        return Order::query()
            ->where('fiscal_year_id', $fiscalYearId)
            ->where(function (Builder $orders) use ($includePendingSales) {
                $orders->whereIn('status', ['confirmed', 'in_production', 'ready'])
                    ->orWhere(function (Builder $deliveredOrders) {
                        $deliveredOrders->where('status', 'delivered')
                            ->where('production_status', 'completed');
                    });
                if ($includePendingSales) {
                    $orders->orWhere('status', 'draft');
                }
            });
    }

    private function orderData(Order $order): array
    {
        return [
            'id' => $order->id,
            'order_number' => $order->order_number,
            'order_date' => $order->order_date,
            'status' => $order->status,
            'production_status' => $order->production_status,
            'production_assignee' => $order->productionAssignee,
            'production_assigned_at' => $order->production_assigned_at,
            'production_archived_at' => $order->production_archived_at,
            'customer' => $order->customer,
            'services' => $order->items
                ->map(fn ($item) => $item->product?->name ?? $item->designation)
                ->filter(fn ($name) => is_string($name) && trim($name) !== '')
                ->unique()
                ->values(),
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
