<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\FiscalYear;
use App\Models\Order;
use App\Services\Secretary\ReceiptPrintService;
use Carbon\Carbon;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class SalesController extends Controller
{
    public function __construct(
        protected ReceiptPrintService $receiptService,
    ) {}

    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'start_date' => ['required', 'date_format:Y-m-d'],
            'end_date' => ['required', 'date_format:Y-m-d', 'after_or_equal:start_date'],
            'status' => ['sometimes', 'string', 'in:all,draft,confirmed,in_production,ready,delivered,cancelled'],
            'search' => ['sometimes', 'nullable', 'string', 'max:150'],
            'page' => ['sometimes', 'integer', 'min:1'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $fiscalYear = $request->attributes->get('active_fiscal_year');
        $this->ensurePeriodWithinFiscalYear(
            $data['start_date'],
            $data['end_date'],
            $fiscalYear,
        );
        $fiscalYearId = $fiscalYear->id;
        $query = $this->salesInPeriod($fiscalYearId, $data['start_date'], $data['end_date'])
            ->with(['customer:id,name,phone', 'user:id,name'])
            ->orderByDesc('order_date')
            ->orderByDesc('id');

        if (($data['status'] ?? 'all') !== 'all') {
            $query->where('status', $data['status']);
        }

        if (! empty($data['search'])) {
            $search = $data['search'];
            $query->where(function (Builder $orders) use ($search) {
                $orders->where('order_number', 'like', "%{$search}%")
                    ->orWhereHas('customer', fn (Builder $customer) => $customer
                        ->where('name', 'like', "%{$search}%")
                        ->orWhere('phone', 'like', "%{$search}%"));
            });
        }

        $summary = $this->salesInPeriod(
            $fiscalYearId,
            $data['start_date'],
            $data['end_date'],
        );
        $validSales = (clone $summary)->whereNotIn('status', ['draft', 'cancelled']);
        $orders = $query->paginate($data['per_page'] ?? 20);

        return response()->json([
            'success' => true,
            'summary' => [
                'orders_count' => (clone $validSales)->count(),
                'sales_total' => (float) (clone $validSales)->sum('total_amount'),
                'paid_total' => (float) (clone $validSales)->sum('paid_amount'),
                'due_total' => (float) (clone $validSales)->sum('due_amount'),
                'cancelled_count' => (clone $summary)->where('status', 'cancelled')->count(),
            ],
            'orders' => $orders,
        ]);
    }

    public function ticket(Request $request, Order $order): JsonResponse
    {
        if ($order->fiscal_year_id !== $request->attributes->get('active_fiscal_year')->id) {
            abort(404);
        }

        return response()->json([
            'success' => true,
            'receipt' => $this->receiptService->formatReceipt($order),
        ]);
    }

    private function salesInPeriod(int $fiscalYearId, string $startDate, string $endDate): Builder
    {
        return Order::query()
            ->where('fiscal_year_id', $fiscalYearId)
            ->where('order_date', '>=', Carbon::parse($startDate)->startOfDay())
            ->where('order_date', '<', Carbon::parse($endDate)->addDay()->startOfDay());
    }

    private function ensurePeriodWithinFiscalYear(
        string $startDate,
        string $endDate,
        FiscalYear $fiscalYear,
    ): void {
        if (
            Carbon::parse($startDate)->lt($fiscalYear->start_date->startOfDay())
            || Carbon::parse($endDate)->gt($fiscalYear->end_date->endOfDay())
        ) {
            throw ValidationException::withMessages([
                'start_date' => ['La période doit rester dans l’exercice fiscal actif.'],
            ]);
        }
    }
}
