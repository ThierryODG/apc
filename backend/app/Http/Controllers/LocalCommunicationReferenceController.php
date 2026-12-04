<?php

namespace App\Http\Controllers;

use App\Models\Customer;
use App\Models\Order;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class LocalCommunicationReferenceController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'type' => ['required', 'string', 'in:orders,customers'],
            'search' => ['sometimes', 'nullable', 'string', 'max:150'],
            'page' => ['sometimes', 'integer', 'min:1'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $search = trim((string) ($data['search'] ?? ''));
        $perPage = $data['per_page'] ?? 50;

        if ($data['type'] === 'customers') {
            $customers = Customer::query()
                ->where('is_active', true)
                ->when($search !== '', function (Builder $query) use ($search) {
                    $query->where(function (Builder $customers) use ($search) {
                        $customers
                            ->where('name', 'like', "%{$search}%")
                            ->orWhere('code', 'like', "%{$search}%")
                            ->orWhere('phone', 'like', "%{$search}%");
                    });
                })
                ->orderBy('name')
                ->paginate($perPage);

            $customers->setCollection(
                $customers->getCollection()->map(fn (Customer $customer) => [
                    'id' => $customer->id,
                    'type' => 'Client',
                    'label' => $customer->name,
                    'details' => array_filter([
                        'Code client' => $customer->code,
                        'Téléphone' => $customer->phone,
                    ], fn (?string $value) => $value !== null && $value !== ''),
                ]),
            );

            return response()->json([
                'success' => true,
                'references' => $customers,
            ]);
        }

        $fiscalYearId = $request->attributes->get('active_fiscal_year')->id;
        $orders = Order::query()
            ->where('fiscal_year_id', $fiscalYearId)
            ->whereIn('status', ['confirmed', 'in_production', 'ready'])
            ->whereIn('production_status', ['new', 'in_progress', 'waiting'])
            ->whereNull('production_archived_at')
            ->with(['customer:id,name,code,phone', 'items.product:id,name'])
            ->when($search !== '', function (Builder $query) use ($search) {
                $query->where(function (Builder $orders) use ($search) {
                    $orders
                        ->where('order_number', 'like', "%{$search}%")
                        ->orWhereHas('customer', fn (Builder $customer) => $customer
                            ->where('name', 'like', "%{$search}%")
                            ->orWhere('code', 'like', "%{$search}%"))
                        ->orWhereHas('items', fn (Builder $items) => $items
                            ->where('designation', 'like', "%{$search}%"))
                        ->orWhereHas('items.product', fn (Builder $products) => $products
                            ->where('name', 'like', "%{$search}%"));
                });
            })
            ->orderByDesc('order_date')
            ->orderByDesc('id')
            ->paginate($perPage);

        $orders->setCollection(
            $orders->getCollection()->map(function (Order $order) {
                $services = $order->items
                    ->map(fn ($item) => $item->product?->name ?? $item->designation)
                    ->filter(fn ($name) => is_string($name) && trim($name) !== '')
                    ->unique()
                    ->values()
                    ->implode(', ');

                return [
                    'id' => $order->id,
                    'type' => 'Commande',
                    'label' => $order->order_number,
                    'details' => array_filter([
                        'Ticket' => $order->order_number,
                        'Client' => $order->customer?->name,
                        'Code client' => $order->customer?->code,
                        'Téléphone' => $order->customer?->phone,
                        'Date' => $order->order_date?->format('d/m/Y'),
                        'État' => match ($order->production_status) {
                            'in_progress' => 'En cours',
                            'waiting' => 'En attente',
                            default => 'Nouvelle',
                        },
                        'Prestations' => $services !== '' ? $services : null,
                    ], fn (?string $value) => $value !== null && $value !== ''),
                ];
            }),
        );

        return response()->json([
            'success' => true,
            'references' => $orders,
        ]);
    }
}
