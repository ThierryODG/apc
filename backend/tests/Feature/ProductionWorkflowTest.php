<?php

namespace Tests\Feature;

use App\Models\FiscalYear;
use App\Models\Order;
use App\Models\Role;
use App\Models\User;
use Database\Seeders\CompanySeeder;
use Database\Seeders\FiscalYearSeeder;
use Database\Seeders\UserSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class ProductionWorkflowTest extends TestCase
{
    use RefreshDatabase;

    protected User $admin;

    protected User $secretary;

    protected User $productionUser;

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
            'email' => 'atelier@example.com',
            'password' => Hash::make('test-password'),
            'role' => 'production',
            'is_active' => true,
        ]);
    }

    public function test_production_role_is_available_by_default_and_can_view_active_orders(): void
    {
        $role = Role::where('slug', 'production')->firstOrFail();
        $this->assertTrue($role->is_system);
        $this->assertSame(
            'Production / Atelier',
            Role::modules()['production'],
        );

        $order = $this->createOrder('PROD-NEW-001');

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders')
            ->assertOk()
            ->assertJsonPath('summary.new', 1)
            ->assertJsonPath('orders.data.0.order_number', $order->order_number)
            ->assertJsonPath('orders.data.0.production_status', 'new');
    }

    public function test_production_user_can_claim_pause_comment_and_complete_an_order(): void
    {
        $order = $this->createOrder('PROD-FLOW-001');

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$order->id}/workflow", [
                'status' => 'in_progress',
                'comment' => 'Lancement de l’impression.',
            ])
            ->assertOk()
            ->assertJsonPath('order.production_status', 'in_progress')
            ->assertJsonPath(
                'order.production_assignee.id',
                $this->productionUser->id,
            )
            ->assertJsonPath(
                'order.production_updates.0.comment',
                'Lancement de l’impression.',
            );

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$order->id}/workflow", [
                'status' => 'waiting',
                'comment' => 'En attente du support.',
            ])
            ->assertOk()
            ->assertJsonPath('order.production_status', 'waiting');

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$order->id}/workflow", [
                'status' => 'completed',
                'comment' => 'Travail terminé.',
            ])
            ->assertOk()
            ->assertJsonPath('order.production_status', 'completed')
            ->assertJsonCount(3, 'order.production_updates');

        $this->assertSame('completed', $order->fresh()->production_status);
        $this->assertSame(
            $this->productionUser->id,
            $order->fresh()->production_assigned_to_user_id,
        );
    }

    public function test_another_production_user_cannot_take_an_assigned_order(): void
    {
        $order = $this->createOrder('PROD-LOCK-001');
        $secondOperator = User::create([
            'name' => 'Second agent atelier',
            'email' => 'atelier-second@example.com',
            'password' => Hash::make('test-password'),
            'role' => 'production',
            'is_active' => true,
        ]);

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$order->id}/workflow", [
                'status' => 'in_progress',
            ])
            ->assertOk();

        $this->actingAs($secondOperator)
            ->patchJson("/api/production/orders/{$order->id}/workflow", [
                'status' => 'waiting',
            ])
            ->assertStatus(409);
    }

    public function test_non_production_user_cannot_access_production_queue(): void
    {
        $this->actingAs($this->secretary)
            ->getJson('/api/production/orders')
            ->assertForbidden();
    }

    public function test_delivered_completed_orders_are_read_only_in_the_production_history(): void
    {
        $order = $this->createOrder('PROD-DELIVERED-001', 'delivered');
        $order->update(['production_status' => 'completed']);

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?status=completed')
            ->assertOk()
            ->assertJsonPath('summary.completed', 1)
            ->assertJsonPath('orders.data.0.order_number', $order->order_number);

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$order->id}/workflow", [
                'status' => 'in_progress',
            ])
            ->assertStatus(409);
    }

    private function createOrder(string $orderNumber, string $status = 'confirmed'): Order
    {
        $fiscalYear = FiscalYear::active();
        $this->assertNotNull($fiscalYear);

        return Order::create([
            'fiscal_year_id' => $fiscalYear->id,
            'order_number' => $orderNumber,
            'user_id' => $this->secretary->id,
            'order_date' => now(),
            'status' => $status,
        ]);
    }
}
