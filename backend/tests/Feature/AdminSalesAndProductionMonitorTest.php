<?php

namespace Tests\Feature;

use App\Models\FiscalYear;
use App\Models\Order;
use App\Models\OrderProductionUpdate;
use App\Models\User;
use Database\Seeders\CompanySeeder;
use Database\Seeders\FiscalYearSeeder;
use Database\Seeders\UserSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminSalesAndProductionMonitorTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $secretary;

    private User $productionUser;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(CompanySeeder::class);
        $this->seed(FiscalYearSeeder::class);
        $this->seed(UserSeeder::class);

        $this->admin = User::where('role', 'admin')->firstOrFail();
        $this->secretary = User::where('role', 'secretary')->firstOrFail();
        $this->productionUser = User::create([
            'name' => 'Agent atelier',
            'email' => 'admin-monitor-atelier@example.com',
            'password' => Hash::make('test-password'),
            'role' => 'production',
            'is_active' => true,
        ]);
    }

    public function test_admin_sales_report_filters_period_and_is_admin_only(): void
    {
        $inside = $this->createOrder('ADMIN-SALE-IN', 'confirmed', now()->startOfDay());
        $this->createOrder('ADMIN-SALE-OUT', 'confirmed', now()->subDays(3));

        $this->actingAs($this->secretary)
            ->getJson('/api/admin/sales?start_date='.now()->toDateString().'&end_date='.now()->toDateString())
            ->assertForbidden();

        $this->actingAs($this->admin)
            ->getJson('/api/admin/sales?start_date='.now()->toDateString().'&end_date='.now()->toDateString())
            ->assertOk()
            ->assertJsonPath('summary.orders_count', 1)
            ->assertJsonPath('orders.data.0.id', $inside->id);

        $this->actingAs($this->admin)
            ->getJson('/api/admin/sales?start_date='.now()->toDateString().'&end_date='.now()->toDateString().'&status=all&search=&page=1&per_page=20')
            ->assertOk()
            ->assertJsonPath('orders.data.0.id', $inside->id);
    }

    public function test_admin_can_consult_ticket_without_granting_secretary_print_route(): void
    {
        $order = $this->createOrder('ADMIN-TICKET-001', 'confirmed', now());

        $this->actingAs($this->admin)
            ->getJson("/api/admin/sales/{$order->id}/ticket")
            ->assertOk()
            ->assertJsonPath('receipt.ticket.order_number', 'ADMIN-TICKET-001');

        $this->actingAs($this->admin)
            ->getJson("/api/secretary/orders/{$order->id}/receipt")
            ->assertForbidden();
    }

    public function test_admin_production_monitor_shows_owner_and_work_history_read_only(): void
    {
        $order = $this->createOrder('ADMIN-MONITOR-001', 'in_production', now());
        $order->update([
            'production_status' => 'waiting',
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now()->subHour(),
        ]);
        OrderProductionUpdate::create([
            'order_id' => $order->id,
            'user_id' => $this->productionUser->id,
            'status' => 'waiting',
            'comment' => 'En attente de validation du BAT.',
        ]);
        $pendingSecretaryOrder = $this->createOrder(
            'ADMIN-MONITOR-PENDING-001',
            'draft',
            now(),
        );

        $this->actingAs($this->admin)
            ->getJson('/api/admin/production/monitor?status=waiting&search=&page=1&per_page=8')
            ->assertOk()
            ->assertJsonPath('summary.waiting', 2)
            ->assertJsonCount(2, 'orders.data')
            ->assertJsonPath('orders.data.0.id', $pendingSecretaryOrder->id)
            ->assertJsonPath('orders.data.0.status', 'draft')
            ->assertJsonPath('orders.data.1.production_assignee.name', 'Agent atelier')
            ->assertJsonPath(
                'orders.data.1.production_updates.0.comment',
                'En attente de validation du BAT.',
            );

        $this->actingAs($this->productionUser)
            ->getJson('/api/admin/production/monitor')
            ->assertForbidden();
    }

    private function createOrder(string $number, string $status, $date): Order
    {
        $fiscalYear = FiscalYear::active();
        $this->assertNotNull($fiscalYear);

        return Order::create([
            'fiscal_year_id' => $fiscalYear->id,
            'order_number' => $number,
            'user_id' => $this->secretary->id,
            'order_date' => $date,
            'status' => $status,
        ]);
    }
}
