<?php

namespace App\Http\Controllers\Secretary;

use App\Http\Controllers\Controller;
use App\Models\CashFlow;
use App\Models\FiscalYear;
use App\Models\Inquiry;
use App\Models\Order;
use App\Models\Payment;
use App\Services\PaymentMethodSettingsService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;

class DashboardController extends Controller
{
    public function index(PaymentMethodSettingsService $paymentMethods): JsonResponse
    {
        $activeYear = FiscalYear::active();
        $yearId = $activeYear?->id;
        $today = Carbon::today();

        $todayOrders = Order::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->whereDate('order_date', $today)
            ->whereNotIn('status', ['cancelled', 'draft']);

        $todaySalesTotal = (float) (clone $todayOrders)->sum('total_amount');
        $todayTicketsCount = (clone $todayOrders)->count();
        $todayRefundedTicketsCount = CashFlow::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->whereDate('flow_date', $today)
            ->where('flow_type', 'out')
            ->where('category', 'vente_remboursement')
            ->where('reference_type', 'order')
            ->whereNotNull('reference_id')
            ->distinct('reference_id')
            ->count('reference_id');

        // Total encaissé aujourd'hui au guichet
        $todayCollected = (float) Payment::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->whereDate('payment_date', $today)
            ->sum('amount')
            - (float) CashFlow::query()
                ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
                ->whereDate('flow_date', $today)
                ->where('flow_type', 'out')
                ->where('category', 'vente_remboursement')
                ->sum('amount');

        // Commandes en cours et impayées
        $ordersInProgress = Order::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->whereIn('status', ['confirmed', 'in_production'])
            ->count();

        $unpaidOrdersCount = Order::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->whereIn('payment_status', ['unpaid', 'partial'])
            ->where('status', '!=', 'cancelled')
            ->count();

        // Devis en attente de réponse
        $pendingInquiriesCount = Inquiry::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->where('status', 'pending')
            ->count();

        // Dernières ventes du guichet
        $recentOrders = Order::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->with(['customer:id,name,phone'])
            ->orderByDesc('id')
            ->limit(8)
            ->get(['id', 'order_number', 'customer_id', 'order_date', 'total_amount', 'paid_amount', 'payment_status', 'status']);

        $month = Carbon::now()->startOfMonth();
        $monthlySales = collect(range(0, 11))->map(function (int $offset) use ($month, $yearId) {
            $start = $month->copy()->subMonths(11 - $offset);
            $end = $start->copy()->endOfMonth();

            return [
                'month' => $start->format('Y-m'),
                'total' => (float) Order::query()
                    ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
                    ->whereBetween('order_date', [$start, $end])
                    ->whereNotIn('status', ['cancelled', 'draft'])
                    ->sum('total_amount'),
            ];
        });

        $ordersByStatus = Order::query()
            ->when($yearId, fn ($q) => $q->where('fiscal_year_id', $yearId))
            ->where('status', '!=', 'cancelled')
            ->selectRaw('status, COUNT(*) as count')
            ->groupBy('status')
            ->orderBy('status')
            ->get()
            ->map(fn ($row) => ['status' => $row->status, 'count' => (int) $row->count]);

        return response()->json([
            'success' => true,
            'scope' => 'secretary',
            'fiscal_year' => $activeYear?->name,
            'payment_methods' => $paymentMethods->all(),
            'summary' => [
                'today_sales_total' => $todaySalesTotal,
                'today_tickets_count' => $todayTicketsCount,
                'today_refunded_tickets_count' => $todayRefundedTicketsCount,
                'today_collected' => $todayCollected,
                'orders_in_progress' => $ordersInProgress,
                'unpaid_orders_count' => $unpaidOrdersCount,
                'pending_inquiries_count' => $pendingInquiriesCount,
            ],
            'charts' => [
                'monthly_sales' => $monthlySales,
                'orders_by_status' => $ordersByStatus,
            ],
            'recent_orders' => $recentOrders,
        ]);
    }
}
