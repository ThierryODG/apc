<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Customer;
use App\Models\Expense;
use App\Models\FiscalYear;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\Payment;
use App\Models\Product;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;

class DashboardController extends Controller
{
    private const SALES_STATUSES = ['confirmed', 'in_production', 'ready', 'delivered'];

    public function index(): JsonResponse
    {
        $activeYear = FiscalYear::active();
        $yearId = $activeYear?->id;
        $ordersQuery = Order::query()->when(
            $yearId,
            fn ($query) => $query->where('fiscal_year_id', $yearId),
            fn ($query) => $query->whereRaw('1 = 0'),
        );
        $salesQuery = (clone $ordersQuery)->whereIn('status', self::SALES_STATUSES);
        $totalTurnover = (float) (clone $salesQuery)->sum('total_amount');
        $totalRefunds = (float) (clone $salesQuery)->sum('refunded_amount');
        $totalCollected = max(0, (float) Payment::query()
            ->where('fiscal_year_id', $yearId ?? 0)
            ->whereHas('order', fn ($query) => $query->whereIn('status', self::SALES_STATUSES))
            ->sum('amount') - $totalRefunds);
        $totalDue = (float) (clone $salesQuery)->sum('due_amount');
        $totalExpenses = (float) Expense::query()
            ->where('fiscal_year_id', $yearId ?? 0)
            ->sum('amount');

        $trackedProducts = Product::query()->where('track_stock', true);
        $stockSummary = [
            'tracked_products' => (clone $trackedProducts)->count(),
            'zero_stock_products' => (clone $trackedProducts)->where('stock_quantity', '<=', 0)->count(),
            'stock_value' => (float) (clone $trackedProducts)
                ->selectRaw('COALESCE(SUM(stock_quantity * unit_price), 0) as aggregate')
                ->value('aggregate'),
        ];

        $usersDistribution = [
            'total' => User::where('is_active', true)->count(),
            'admins' => User::where('role', 'admin')->where('is_active', true)->count(),
            'secretaries' => User::where('role', 'secretary')->where('is_active', true)->count(),
            'accountants' => User::where('role', 'accounting')->where('is_active', true)->count(),
        ];

        $periodStart = $activeYear
            ? $activeYear->start_date->copy()->startOfMonth()
            : Carbon::now()->startOfYear();
        $periodEnd = $activeYear
            ? $activeYear->end_date->copy()->startOfMonth()
            : Carbon::now()->endOfYear()->startOfMonth();
        $monthLabels = [
            1 => 'Janvier', 2 => 'Février', 3 => 'Mars', 4 => 'Avril',
            5 => 'Mai', 6 => 'Juin', 7 => 'Juillet', 8 => 'Août',
            9 => 'Septembre', 10 => 'Octobre', 11 => 'Novembre', 12 => 'Décembre',
        ];
        $months = [];
        $cursor = $periodStart->copy();
        while ($cursor <= $periodEnd) {
            $key = $cursor->format('Y-m');
            $total = (float) (clone $salesQuery)
                ->whereYear('order_date', (int) $cursor->format('Y'))
                ->whereMonth('order_date', (int) $cursor->format('m'))
                ->sum('total_amount');
            $months[] = [
                'index' => count($months) + 1,
                'month' => (int) $cursor->format('m'),
                'year' => (int) $cursor->format('Y'),
                'label' => $monthLabels[(int) $cursor->format('m')],
                'period' => $key,
                'total' => $total,
            ];
            $cursor->addMonth();
        }
        $topMonth = collect($months)->sortByDesc('total')->first() ?? [
            'index' => null,
            'month' => null,
            'label' => '—',
            'total' => 0,
        ];

        $eligibleOrder = fn ($query) => $query
            ->where('fiscal_year_id', $yearId ?? 0)
            ->whereIn('status', self::SALES_STATUSES);
        $topProducts = OrderItem::query()
            ->whereHas('order', $eligibleOrder)
            ->selectRaw('designation, SUM(total) AS total_sales, SUM(quantity) AS quantity_sold')
            ->groupBy('designation')
            ->orderByDesc('total_sales')
            ->limit(5)
            ->get();

        $topGroups = OrderItem::query()
            ->whereHas('order', $eligibleOrder)
            ->with('product.category:id,name')
            ->get(['product_id', 'total'])
            ->groupBy(fn (OrderItem $item) => $item->product?->category?->name ?? '')
            ->map(fn ($items, $name) => [
                'name' => $name,
                'total_sales' => (float) $items->sum('total'),
            ])
            ->filter(fn ($group) => $group['name'] !== '')
            ->sortByDesc('total_sales')
            ->take(5)
            ->values();

        $topCustomers = (clone $salesQuery)
            ->whereNotNull('customer_id')
            ->with('customer:id,name')
            ->selectRaw('customer_id, SUM(total_amount) AS total_sales')
            ->groupBy('customer_id')
            ->orderByDesc('total_sales')
            ->limit(5)
            ->get()
            ->map(fn (Order $order) => [
                'name' => $order->customer?->name ?? '',
                'total_sales' => (float) $order->total_sales,
            ]);

        $hourlySales = (clone $salesQuery)
            ->whereDate('order_date', Carbon::today())
            ->get(['order_date', 'total_amount'])
            ->groupBy(fn (Order $order) => $order->order_date->format('H'))
            ->map(fn ($orders, $hour) => [
                'hour' => $hour,
                'total' => (float) $orders->sum('total_amount'),
            ])
            ->sortKeys()
            ->values();

        $recentOrders = (clone $ordersQuery)
            ->where('status', '!=', 'cancelled')
            ->with('customer:id,name')
            ->orderByDesc('order_date')
            ->limit(25)
            ->get(['id', 'order_number', 'customer_id', 'order_date', 'status', 'total_amount', 'due_amount']);

        return response()->json([
            'success' => true,
            'scope' => 'admin',
            'fiscal_year' => $activeYear ? [
                'id' => $activeYear->id,
                'name' => $activeYear->name,
                'code' => $activeYear->code,
                'start_date' => $activeYear->start_date->format('Y-m-d'),
                'end_date' => $activeYear->end_date->format('Y-m-d'),
            ] : null,
            'metrics' => [
                'total_turnover' => $totalTurnover,
                'total_collected' => $totalCollected,
                'total_due' => $totalDue,
                'total_expenses' => $totalExpenses,
                'cash_result' => $totalCollected - $totalExpenses,
                'total_customers' => Customer::where('is_active', true)->count(),
                'total_orders' => (clone $ordersQuery)->where('status', '!=', 'cancelled')->count(),
                'orders_in_progress' => (clone $ordersQuery)->whereIn('status', ['confirmed', 'in_production', 'ready'])->count(),
                'orders_to_deliver' => (clone $ordersQuery)->whereIn('status', ['ready'])->count(),
                'unpaid_orders' => (clone $salesQuery)->where('due_amount', '>', 0)->count(),
            ],
            'stock' => $stockSummary,
            'users_distribution' => $usersDistribution,
            'monthly_sales' => [
                'year' => $activeYear?->name ?? (string) Carbon::now()->year,
                'months' => $months,
                'total' => array_sum(array_column($months, 'total')),
                'top_month' => $topMonth,
            ],
            'top_products' => $topProducts,
            'top_product_groups' => $topGroups,
            'top_customers' => $topCustomers,
            'hourly_sales' => $hourlySales,
            'recent_orders' => $recentOrders,
            'not_tracked' => [
                'supplier_debts',
                'attendance_and_absences',
                'machine_incidents',
                'customer_complaints',
                'stock_variance',
            ],
        ]);
    }
}
