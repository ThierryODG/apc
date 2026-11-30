<?php

namespace Tests\Feature;

use App\Models\DailyRegister;
use App\Models\CashFlow;
use App\Models\FiscalYear;
use App\Models\Customer;
use App\Models\Order;
use App\Models\Payment;
use App\Models\User;
use Database\Seeders\CompanySeeder;
use Database\Seeders\FiscalYearSeeder;
use Database\Seeders\UserSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminReportsTest extends TestCase
{
    use RefreshDatabase;

    protected User $admin;
    protected User $accountant;
    protected FiscalYear $fiscalYear;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(CompanySeeder::class);
        $this->seed(FiscalYearSeeder::class);
        $this->seed(UserSeeder::class);

        $this->admin = User::where('role', 'admin')->firstOrFail();
        $this->accountant = User::where('role', 'accounting')->firstOrFail();
        $this->fiscalYear = FiscalYear::active();
    }

    public function test_admin_can_view_financial_reports_for_a_fiscal_year(): void
    {
        $response = $this->actingAs($this->admin)->getJson(
            '/api/admin/reports?fiscal_year_id='.$this->fiscalYear->id,
        );

        $response->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('fiscal_year.id', $this->fiscalYear->id)
            ->assertJsonStructure([
                'company' => ['name'],
                'summary' => [
                    'orders_count',
                    'sales_total',
                    'payments_total',
                    'receivables_total',
                    'cash_in_total',
                    'cash_out_total',
                ],
                'monthly',
                'order_statuses',
                'payment_methods',
                'top_customers',
            ]);
    }

    public function test_report_totals_exclude_cancelled_sales_and_include_outstanding_balances(): void
    {
            $customer = Customer::create([
                'code' => 'CLI-REPORT-001',
                'name' => 'Client rapport',
                'is_active' => true,
            ]);
            $order = Order::create([
                'fiscal_year_id' => $this->fiscalYear->id,
                'order_number' => 'CMD-REPORT-001',
                'customer_id' => $customer->id,
                'user_id' => $this->accountant->id,
                'order_date' => now(),
                'status' => 'confirmed',
                'total_amount' => 10000,
                'paid_amount' => 7500,
                'due_amount' => 2500,
                'payment_status' => 'partial',
            ]);
            Payment::create([
                'fiscal_year_id' => $this->fiscalYear->id,
                'order_id' => $order->id,
                'user_id' => $this->accountant->id,
                'receipt_number' => 'REC-REPORT-001',
                'payment_method' => 'mobile_money',
                'amount' => 7500,
                'payment_date' => now(),
            ]);
            Order::create([
                'fiscal_year_id' => $this->fiscalYear->id,
                'order_number' => 'CMD-REPORT-002',
                'user_id' => $this->accountant->id,
                'order_date' => now(),
                'status' => 'cancelled',
                'total_amount' => 4000,
                'due_amount' => 0,
                'payment_status' => 'cancelled',
            ]);

            $response = $this->actingAs($this->admin)->getJson(
                '/api/admin/reports?fiscal_year_id='.$this->fiscalYear->id,
            );

            $response->assertOk()
                ->assertJsonPath('summary.orders_count', 1)
                ->assertJsonPath('summary.cancelled_orders_count', 1)
                ->assertJsonPath('summary.sales_total', 10000)
                ->assertJsonPath('summary.payments_total', 7500)
                ->assertJsonPath('summary.receivables_total', 2500)
                ->assertJsonPath('top_customers.0.name', 'Client rapport')
                ->assertJsonPath('top_customers.0.due_total', 2500);
    }

    public function test_monthly_report_accumulates_sales_from_each_day(): void
    {
        $firstDate = $this->fiscalYear->start_date
            ->copy()
            ->addMonthNoOverflow()
            ->startOfMonth();
        $secondDate = $firstDate->copy()->addDay();

        foreach ([
            ['order_number' => 'CMD-REPORT-MONTH-001', 'date' => $firstDate, 'total' => 1200],
            ['order_number' => 'CMD-REPORT-MONTH-002', 'date' => $secondDate, 'total' => 3400],
        ] as $sale) {
            Order::create([
                'fiscal_year_id' => $this->fiscalYear->id,
                'order_number' => $sale['order_number'],
                'user_id' => $this->accountant->id,
                'order_date' => $sale['date'],
                'status' => 'confirmed',
                'total_amount' => $sale['total'],
                'due_amount' => $sale['total'],
            ]);
        }

        $monthIndex = (($firstDate->year - $this->fiscalYear->start_date->year) * 12)
            + $firstDate->month
            - $this->fiscalYear->start_date->month;
        $this->actingAs($this->admin)
            ->getJson('/api/admin/reports?fiscal_year_id='.$this->fiscalYear->id)
            ->assertOk()
            ->assertJsonPath("monthly.{$monthIndex}.orders_count", 2)
            ->assertJsonPath("monthly.{$monthIndex}.sales_total", 4600);
    }

    public function test_admin_can_monitor_open_and_closed_cash_registers(): void
    {
        $this->actingAs($this->accountant)
            ->postJson('/api/accounting/daily-register/open', ['opening_balance' => 25000])
            ->assertCreated();

        $open = $this->actingAs($this->admin)->getJson(
            '/api/admin/daily-registers?fiscal_year_id='.$this->fiscalYear->id,
        );

        $open->assertOk()
            ->assertJsonPath('summary.open_count', 1)
            ->assertJsonPath('registers.data.0.status', 'open')
            ->assertJsonPath('registers.data.0.user.name', $this->accountant->name)
            ->assertJsonStructure(['registers' => ['data' => [['live_theoretical_balance']]]]);

        $register = DailyRegister::firstOrFail();
        $register->update([
            'status' => 'closed',
            'closed_at' => now(),
            'expected_closing_balance' => 25000,
            'actual_closing_balance' => 24000,
            'discrepancy' => -1000,
        ]);

        $closed = $this->actingAs($this->admin)->getJson(
            '/api/admin/daily-registers?fiscal_year_id='.$this->fiscalYear->id.'&status=closed',
        );

        $closed->assertOk()
            ->assertJsonPath('summary.closed_count', 1)
            ->assertJsonPath('summary.discrepancies_count', 1)
            ->assertJsonPath('registers.data.0.discrepancy', '-1000.00');
    }

    public function test_cash_register_does_not_count_cash_payments_twice(): void
    {
        $this->actingAs($this->accountant)->postJson(
            '/api/accounting/daily-register/open',
            ['opening_balance' => 25000],
        )->assertCreated();

        $order = Order::create([
            'fiscal_year_id' => $this->fiscalYear->id,
            'order_number' => 'CMD-CASH-001',
            'user_id' => $this->accountant->id,
            'order_date' => now(),
            'status' => 'confirmed',
            'total_amount' => 7500,
            'paid_amount' => 7500,
            'due_amount' => 0,
            'payment_status' => 'paid',
        ]);
        Payment::create([
            'fiscal_year_id' => $this->fiscalYear->id,
            'order_id' => $order->id,
            'user_id' => $this->accountant->id,
            'receipt_number' => 'REC-CASH-001',
            'payment_method' => 'cash',
            'amount' => 7500,
            'payment_date' => now(),
        ]);
        CashFlow::create([
            'fiscal_year_id' => $this->fiscalYear->id,
            'user_id' => $this->accountant->id,
            'flow_type' => 'in',
            'category' => 'reglement_client',
            'amount' => 7500,
            'payment_method' => 'cash',
            'description' => 'Règlement du ticket CMD-CASH-001',
            'flow_date' => now(),
        ]);

        $this->actingAs($this->accountant)
            ->getJson('/api/accounting/daily-register/current')
            ->assertOk()
            ->assertJsonPath('live_calculation.cash_sales_today', 7500)
            ->assertJsonPath('live_calculation.other_cash_in', 0)
            ->assertJsonPath('live_calculation.theoretical_closing_balance', 32500);
    }

    public function test_non_admin_cannot_access_administrative_reports(): void
    {
        $this->actingAs($this->accountant)->getJson(
            '/api/admin/reports?fiscal_year_id='.$this->fiscalYear->id,
        )->assertForbidden();
    }

    public function test_cash_journal_records_and_filters_manual_movements(): void
    {
        $this->actingAs($this->accountant)->postJson('/api/accounting/cash-flows', [
            'flow_type' => 'in',
            'category' => 'autre_entree',
            'amount' => 7500,
            'payment_method' => 'cash',
            'description' => 'Apport de fonds en espèces',
            'flow_date' => now()->toDateTimeString(),
        ])->assertCreated()
            ->assertJsonPath('cash_flow.flow_type', 'in')
            ->assertJsonPath('cash_flow.category', 'autre_entree');

        $response = $this->actingAs($this->accountant)->getJson(
            '/api/accounting/cash-flows?flow_type=in',
        );

        $response->assertOk()
            ->assertJsonPath('summary.total_in', 7500)
            ->assertJsonPath('summary.total_out', 0)
            ->assertJsonPath('cash_flows.data.0.flow_type', 'in')
            ->assertJsonStructure([
                'cash_flows' => ['data' => [['flow_date', 'category', 'payment_method', 'user']]],
            ]);
    }
}
