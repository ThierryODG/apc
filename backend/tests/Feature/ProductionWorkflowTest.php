<?php

namespace Tests\Feature;

use App\Models\FiscalYear;
use App\Models\Customer;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\Product;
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
        $this->createOrder('PROD-SECRETARY-PENDING-001', 'draft');

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders')
            ->assertOk()
            ->assertJsonPath('summary.new', 1)
            ->assertJsonPath('summary.waiting', 1)
            ->assertJsonPath('orders.data.0.order_number', $order->order_number)
            ->assertJsonPath('orders.data.0.production_status', 'new');
    }

    public function test_local_communication_reference_lookup_is_shared_and_excludes_closed_orders(): void
    {
        $customer = Customer::create([
            'code' => 'CHAT-CLIENT-001',
            'name' => 'Client actif',
        ]);
        $inactiveCustomer = Customer::create([
            'code' => 'CHAT-CLIENT-002',
            'name' => 'Client inactif',
            'is_active' => false,
        ]);
        $activeOrder = $this->createOrder('CHAT-ACTIVE-001');
        $activeOrder->update(['customer_id' => $customer->id]);
        $completedOrder = $this->createOrder('CHAT-COMPLETED-001');
        $completedOrder->update(['production_status' => 'completed']);
        $draftOrder = $this->createOrder('CHAT-DRAFT-001', 'draft');
        $draftOrder->update(['customer_id' => $inactiveCustomer->id]);

        $accountingUser = User::create([
            'name' => 'Comptable',
            'email' => 'chat-accounting@example.com',
            'password' => Hash::make('test-password'),
            'role' => 'accounting',
            'is_active' => true,
        ]);

        $this->actingAs($accountingUser)
            ->getJson('/api/local-communications/references?type=orders')
            ->assertOk()
            ->assertJsonCount(1, 'references.data')
            ->assertJsonPath('references.data.0.id', $activeOrder->id)
            ->assertJsonPath('references.data.0.label', 'CHAT-ACTIVE-001')
            ->assertJsonPath('references.data.0.details.Client', 'Client actif');

        $this->actingAs($this->productionUser)
            ->getJson('/api/local-communications/references?type=customers')
            ->assertOk()
            ->assertJsonCount(1, 'references.data')
            ->assertJsonPath('references.data.0.id', $customer->id)
            ->assertJsonPath('references.data.0.label', 'Client actif');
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

    public function test_queue_separates_available_work_and_today_assignments(): void
    {
        $availableOrder = $this->createOrder('PROD-AVAILABLE-001');
        $availableOrder->update(['order_date' => now()->subDay()]);
        $myOrder = $this->createOrder('PROD-MINE-001');
        $myOrder->update([
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now(),
        ]);
        $myInProgressOrder = $this->createOrder('PROD-MY-PROGRESS-001');
        $myInProgressOrder->update([
            'production_status' => 'in_progress',
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now(),
        ]);
        $yesterdayOrder = $this->createOrder('PROD-YESTERDAY-001');
        $yesterdayOrder->update([
            'order_date' => now(),
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now()->subDay(),
        ]);
        $yesterdayCompletedOrder = $this->createOrder('PROD-YESTERDAY-COMPLETED-001');
        $yesterdayCompletedOrder->update([
            'production_status' => 'completed',
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now()->subDay(),
        ]);
        $otherOperator = User::create([
            'name' => 'Second agent atelier',
            'email' => 'atelier-private@example.com',
            'password' => Hash::make('test-password'),
            'role' => 'production',
            'is_active' => true,
        ]);
        $otherOrder = $this->createOrder('PROD-PRIVATE-001');
        $otherOrder->update([
            'production_assigned_to_user_id' => $otherOperator->id,
            'production_assigned_at' => now(),
        ]);
        $otherInProgressOrder = $this->createOrder('PROD-PRIVATE-PROGRESS-001');
        $otherInProgressOrder->update([
            'production_status' => 'in_progress',
            'production_assigned_to_user_id' => $otherOperator->id,
            'production_assigned_at' => now(),
        ]);

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?queue=available')
            ->assertOk()
            ->assertJsonCount(2, 'orders.data')
            ->assertJsonPath('summary.new', 3)
            ->assertJsonPath('summary.in_progress', 1)
            ->assertJsonPath('orders.data.0.id', $yesterdayOrder->id)
            ->assertJsonPath('orders.data.1.id', $availableOrder->id)
            ->assertJsonMissing(['order_number' => $myOrder->order_number])
            ->assertJsonMissing(['order_number' => $otherOrder->order_number]);

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?queue=mine')
            ->assertOk()
            ->assertJsonCount(2, 'orders.data')
            ->assertJsonPath('summary.new', 3)
            ->assertJsonPath('summary.in_progress', 1)
            ->assertJsonPath('orders.data.0.id', $myInProgressOrder->id)
            ->assertJsonPath('orders.data.1.id', $myOrder->id)
            ->assertJsonMissing(['order_number' => $availableOrder->order_number])
            ->assertJsonMissing(['order_number' => $otherOrder->order_number])
            ->assertJsonMissing(['order_number' => $yesterdayOrder->order_number])
            ->assertJsonMissing([
                'order_number' => $yesterdayCompletedOrder->order_number,
            ]);

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?queue=completed')
            ->assertOk()
            ->assertJsonCount(0, 'orders.data')
            ->assertJsonPath('summary.new', 3)
            ->assertJsonPath('summary.in_progress', 1)
            ->assertJsonPath('summary.completed', 0);

        $this->actingAs($this->productionUser)
            ->getJson("/api/production/orders/{$otherOrder->id}")
            ->assertNotFound();

        $this->actingAs($otherOperator)
            ->getJson('/api/production/orders?queue=mine')
            ->assertOk()
            ->assertJsonPath('summary.in_progress', 1)
            ->assertJsonCount(2, 'orders.data')
            ->assertJsonPath('orders.data.0.id', $otherInProgressOrder->id)
            ->assertJsonPath('orders.data.1.id', $otherOrder->id);

        $this->actingAs($otherOperator)
            ->patchJson("/api/production/orders/{$yesterdayOrder->id}/workflow", [
                'status' => 'in_progress',
            ])
            ->assertOk()
            ->assertJsonPath(
                'order.production_assignee.id',
                $otherOperator->id,
            );
    }

    public function test_owner_can_archive_completed_work_without_deleting_it(): void
    {
        $order = $this->createOrder('PROD-ARCHIVE-001');
        $order->update([
            'production_status' => 'completed',
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now(),
        ]);

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?queue=completed')
            ->assertOk()
            ->assertJsonCount(1, 'orders.data')
            ->assertJsonPath('orders.data.0.id', $order->id);

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$order->id}/archive")
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertNotNull($order->fresh()->production_archived_at);
        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?queue=mine')
            ->assertOk()
            ->assertJsonMissing(['order_number' => $order->order_number]);
    }

    public function test_user_cannot_archive_incomplete_or_another_users_work(): void
    {
        $incompleteOrder = $this->createOrder('PROD-ARCHIVE-INCOMPLETE-001');
        $incompleteOrder->update([
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now(),
        ]);
        $otherOperator = User::create([
            'name' => 'Archive owner',
            'email' => 'archive-owner@example.com',
            'password' => Hash::make('test-password'),
            'role' => 'production',
            'is_active' => true,
        ]);
        $otherOrder = $this->createOrder('PROD-ARCHIVE-OTHER-001');
        $otherOrder->update([
            'production_status' => 'completed',
            'production_assigned_to_user_id' => $otherOperator->id,
            'production_assigned_at' => now(),
        ]);

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$incompleteOrder->id}/archive")
            ->assertStatus(409);

        $this->actingAs($this->productionUser)
            ->patchJson("/api/production/orders/{$otherOrder->id}/archive")
            ->assertNotFound();
    }

    public function test_queue_search_and_service_label_use_the_catalog_product_name(): void
    {
        $order = $this->createOrder('PROD-CATALOG-001');
        $product = Product::create([
            'code' => 'PROD-CATALOG-001',
            'name' => 'Carte de visite premium',
        ]);
        OrderItem::create([
            'order_id' => $order->id,
            'product_id' => $product->id,
            'designation' => 'Impression personnalisée',
        ]);

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?queue=available&search=Carte')
            ->assertOk()
            ->assertJsonCount(1, 'orders.data')
            ->assertJsonPath('orders.data.0.id', $order->id)
            ->assertJsonPath('orders.data.0.services.0', 'Carte de visite premium');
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
        $order->update([
            'production_status' => 'completed',
            'production_assigned_to_user_id' => $this->productionUser->id,
            'production_assigned_at' => now(),
        ]);

        $this->actingAs($this->productionUser)
            ->getJson('/api/production/orders?queue=completed')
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
