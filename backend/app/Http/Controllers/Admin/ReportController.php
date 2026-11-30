<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\CashFlow;
use App\Models\Company;
use App\Models\DailyRegister;
use App\Models\FiscalYear;
use App\Models\Inquiry;
use App\Models\Order;
use App\Models\Payment;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ReportController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'fiscal_year_id' => ['required', 'integer', 'exists:fiscal_years,id'],
        ]);
        $fiscalYear = FiscalYear::findOrFail($validated['fiscal_year_id']);
        $start = $fiscalYear->start_date->copy()->startOfDay();
        $end = $fiscalYear->end_date->copy()->endOfDay();
        $orders = Order::where('fiscal_year_id', $fiscalYear->id)
            ->whereBetween('order_date', [$start, $end]);
        $validOrders = (clone $orders)->whereNotIn('status', ['cancelled', 'draft']);
        $payments = Payment::where('fiscal_year_id', $fiscalYear->id)
            ->whereBetween('payment_date', [$start, $end]);

        $monthlyTotals = [];
        $salesByDay = (clone $validOrders)
            ->selectRaw('DATE(order_date) as operation_date, COUNT(*) as orders_count, SUM(total_amount) as sales_total')
            ->groupBy('operation_date')
            ->get();
        foreach ($salesByDay as $day) {
            $monthKey = substr($day->operation_date, 0, 7);
            $monthlyTotals[$monthKey] ??= [
                'orders_count' => 0,
                'sales_total' => 0.0,
                'payments_total' => 0.0,
                'cash_in' => 0.0,
                'cash_out' => 0.0,
            ];
            $monthlyTotals[$monthKey]['orders_count'] += (int) $day->orders_count;
            $monthlyTotals[$monthKey]['sales_total'] += (float) $day->sales_total;
        }

        $paymentsByDay = (clone $payments)
            ->selectRaw('DATE(payment_date) as operation_date, SUM(amount) as payments_total')
            ->groupBy('operation_date')
            ->get();
        foreach ($paymentsByDay as $day) {
            $monthKey = substr($day->operation_date, 0, 7);
            $monthlyTotals[$monthKey] ??= [
                'orders_count' => 0,
                'sales_total' => 0.0,
                'payments_total' => 0.0,
                'cash_in' => 0.0,
                'cash_out' => 0.0,
            ];
            $monthlyTotals[$monthKey]['payments_total'] += (float) $day->payments_total;
        }

        $cashFlowsByDay = CashFlow::where('fiscal_year_id', $fiscalYear->id)
            ->whereBetween('flow_date', [$start, $end])
            ->selectRaw(
                "DATE(flow_date) as operation_date, SUM(CASE WHEN flow_type = 'in' THEN amount ELSE 0 END) as cash_in, SUM(CASE WHEN flow_type = 'out' THEN amount ELSE 0 END) as cash_out",
            )
            ->groupBy('operation_date')
            ->get();
        foreach ($cashFlowsByDay as $day) {
            $monthKey = substr($day->operation_date, 0, 7);
            $monthlyTotals[$monthKey] ??= [
                'orders_count' => 0,
                'sales_total' => 0.0,
                'payments_total' => 0.0,
                'cash_in' => 0.0,
                'cash_out' => 0.0,
            ];
            $monthlyTotals[$monthKey]['cash_in'] += (float) $day->cash_in;
            $monthlyTotals[$monthKey]['cash_out'] += (float) $day->cash_out;
        }

        $monthly = [];
        for ($month = $start->copy()->startOfMonth(); $month->lte($end); $month->addMonth()) {
            $totals = $monthlyTotals[$month->format('Y-m')] ?? [];
            $monthly[] = [
                'label' => $month->format('m/Y'),
                'orders_count' => $totals['orders_count'] ?? 0,
                'sales_total' => $totals['sales_total'] ?? 0.0,
                'payments_total' => $totals['payments_total'] ?? 0.0,
                'cash_in' => $totals['cash_in'] ?? 0.0,
                'cash_out' => $totals['cash_out'] ?? 0.0,
            ];
        }

        $topCustomers = (clone $validOrders)
            ->selectRaw('customer_id, COUNT(*) as orders_count, SUM(total_amount) as sales_total, SUM(due_amount) as due_total')
            ->with('customer:id,name')
            ->groupBy('customer_id')
            ->orderByDesc('sales_total')
            ->limit(10)
            ->get()
            ->map(fn (Order $order): array => [
                'name' => $order->customer?->name ?? 'Client comptoir',
                'orders_count' => (int) $order->orders_count,
                'sales_total' => (float) $order->sales_total,
                'due_total' => (float) $order->due_total,
            ]);

        $statusCounts = (clone $orders)
            ->selectRaw('status, COUNT(*) as total')
            ->groupBy('status')
            ->pluck('total', 'status');
        $paymentMethods = (clone $payments)
            ->selectRaw('payment_method, COUNT(*) as payments_count, SUM(amount) as amount_total')
            ->groupBy('payment_method')
            ->get()
            ->map(fn (Payment $payment): array => [
                'method' => $payment->payment_method,
                'payments_count' => (int) $payment->payments_count,
                'amount_total' => (float) $payment->amount_total,
            ]);
        $cashTotals = CashFlow::where('fiscal_year_id', $fiscalYear->id)
            ->whereBetween('flow_date', [$start, $end])
            ->selectRaw('flow_type, SUM(amount) as amount_total')
            ->groupBy('flow_type')
            ->pluck('amount_total', 'flow_type');

        return response()->json([
            'success' => true,
            'company' => Company::current(),
            'fiscal_year' => $fiscalYear,
            'summary' => [
                'orders_count' => (clone $validOrders)->count(),
                'cancelled_orders_count' => (clone $orders)->where('status', 'cancelled')->count(),
                'sales_total' => (float) (clone $validOrders)->sum('total_amount'),
                'payments_total' => (float) $payments->sum('amount'),
                'refunds_total' => (float) (clone $orders)->sum('refunded_amount'),
                'receivables_total' => (float) (clone $validOrders)->sum('due_amount'),
                'average_order_total' => (float) ((clone $validOrders)->avg('total_amount') ?? 0),
                'quotes_count' => Inquiry::where('fiscal_year_id', $fiscalYear->id)
                    ->whereBetween('created_at', [$start, $end])
                    ->count(),
                'open_receivables_count' => (clone $validOrders)
                    ->whereIn('payment_status', ['unpaid', 'partial'])
                    ->where('due_amount', '>', 0)
                    ->count(),
                'cash_in_total' => (float) ($cashTotals['in'] ?? 0),
                'cash_out_total' => (float) ($cashTotals['out'] ?? 0),
                'cash_balance' => (float) ($cashTotals['in'] ?? 0) - (float) ($cashTotals['out'] ?? 0),
            ],
            'monthly' => $monthly,
            'order_statuses' => $statusCounts,
            'payment_methods' => $paymentMethods,
            'top_customers' => $topCustomers,
        ]);
    }

    public function dailyRegisters(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'fiscal_year_id' => ['required', 'integer', 'exists:fiscal_years,id'],
            'status' => ['nullable', 'in:open,closed'],
            'per_page' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        $query = DailyRegister::where('fiscal_year_id', $validated['fiscal_year_id'])
            ->with('user:id,name')
            ->orderByDesc('register_date')
            ->orderByDesc('opened_at');

        if (! empty($validated['status'])) {
            $query->where('status', $validated['status']);
        }

        $registers = $query->paginate($validated['per_page'] ?? 15);
        $today = Carbon::today();
        $registers->getCollection()->transform(function (DailyRegister $register) use ($today): DailyRegister {
            if ($register->status !== 'open') {
                return $register;
            }

            $date = $register->register_date->toDateString();
            $cashSales = (float) Payment::where('fiscal_year_id', $register->fiscal_year_id)
                ->whereDate('payment_date', $date)
                ->where('payment_method', 'cash')
                ->sum('amount');
            $otherCashIn = (float) CashFlow::where('fiscal_year_id', $register->fiscal_year_id)
                ->whereDate('flow_date', $date)
                ->where('flow_type', 'in')
                ->where('payment_method', 'cash')
                ->whereNotIn('category', ['vente_comptoir', 'reglement_client'])
                ->sum('amount');
            $cashOut = (float) CashFlow::where('fiscal_year_id', $register->fiscal_year_id)
                ->whereDate('flow_date', $date)
                ->where('flow_type', 'out')
                ->where('payment_method', 'cash')
                ->sum('amount');

            $register->setAttribute('live_cash_sales', $cashSales);
            $register->setAttribute('live_cash_in', $otherCashIn);
            $register->setAttribute('live_cash_out', $cashOut);
            $register->setAttribute(
                'live_theoretical_balance',
                (float) $register->opening_balance + $cashSales + $otherCashIn - $cashOut,
            );

            return $register;
        });

        $baseQuery = DailyRegister::where('fiscal_year_id', $validated['fiscal_year_id']);

        return response()->json([
            'success' => true,
            'registers' => $registers,
            'summary' => [
                'open_count' => (clone $baseQuery)->where('status', 'open')->count(),
                'closed_count' => (clone $baseQuery)->where('status', 'closed')->count(),
                'discrepancies_count' => (clone $baseQuery)
                    ->where('status', 'closed')
                    ->whereRaw('ABS(discrepancy) > 0.01')
                    ->count(),
                'discrepancies_total' => (float) (clone $baseQuery)
                    ->where('status', 'closed')
                    ->selectRaw('COALESCE(SUM(ABS(discrepancy)), 0) as total')
                    ->value('total'),
                'open_today' => (clone $baseQuery)
                    ->whereDate('register_date', $today)
                    ->where('status', 'open')
                    ->exists(),
            ],
        ]);
    }
}
