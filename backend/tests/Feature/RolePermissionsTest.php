<?php

namespace Tests\Feature;

use App\Models\Company;
use App\Models\Expense;
use App\Models\FiscalYear;
use App\Models\Order;
use App\Models\Payment;
use App\Models\Product;
use App\Models\ProductCategory;
use App\Models\Role;
use App\Models\User;
use Database\Seeders\CompanySeeder;
use Database\Seeders\FiscalYearSeeder;
use Database\Seeders\UserSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class RolePermissionsTest extends TestCase
{
    use RefreshDatabase;

    protected User $admin;

    protected User $secretary;

    protected User $accountant;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(CompanySeeder::class);
        $this->seed(FiscalYearSeeder::class);
        $this->seed(UserSeeder::class);

        $this->admin = User::where('role', 'admin')->first();
        $this->secretary = User::where('role', 'secretary')->first();
        $this->accountant = User::where('role', 'accounting')->first();
    }

    public function test_secretary_cannot_access_accounting_dashboard(): void
    {
        $response = $this->actingAs($this->secretary)->getJson('/api/accounting/dashboard');
        $response->assertStatus(403)
            ->assertJsonPath('success', false);
    }

    public function test_accountant_cannot_access_secretary_orders(): void
    {
        $response = $this->actingAs($this->accountant)->getJson('/api/secretary/orders');
        $response->assertStatus(403)
            ->assertJsonPath('success', false);
    }

    public function test_secretary_cannot_access_admin_company_settings(): void
    {
        $response = $this->actingAs($this->secretary)->getJson('/api/admin/company');
        $response->assertStatus(403);
    }

    public function test_readiness_endpoint_checks_database_connectivity(): void
    {
        $this->getJson('/api/health')
            ->assertOk()
            ->assertJsonPath('status', 'ready');
    }

    public function test_admin_user_list_is_paginated_and_user_can_be_updated(): void
    {
        $this->actingAs($this->admin)
            ->getJson('/api/admin/users?per_page=1')
            ->assertOk()
            ->assertJsonPath('users.per_page', 1)
            ->assertJsonCount(1, 'users.data');

        $this->actingAs($this->admin)
            ->putJson('/api/admin/users/'.$this->secretary->id, [
                'name' => 'Secrétaire modifiée',
                'email' => $this->secretary->email,
                'role' => 'secretary',
                'phone' => '+225 00 00 00 00',
                'password' => 'changed-pass-123',
            ])
            ->assertOk()
            ->assertJsonPath('user.name', 'Secrétaire modifiée');

        $this->assertTrue(Hash::check('changed-pass-123', $this->secretary->fresh()->password));
    }

    public function test_production_role_is_listed_and_can_be_assigned_to_a_user(): void
    {
        $this->actingAs($this->admin)
            ->getJson('/api/admin/roles')
            ->assertOk()
            ->assertJsonFragment([
                'slug' => 'production',
                'name' => 'Production / Atelier',
                'is_system' => true,
            ]);

        $this->actingAs($this->admin)
            ->postJson('/api/admin/users', [
                'name' => 'Opérateur atelier',
                'email' => 'atelier.user@example.com',
                'password' => 'atelier-pass-123',
                'role' => 'production',
            ])
            ->assertCreated()
            ->assertJsonPath('user.role', 'production');
    }

    public function test_role_name_is_a_string_when_user_role_is_not_selected(): void
    {
        $user = User::query()
            ->select(['id', 'name'])
            ->whereKey($this->secretary->id)
            ->firstOrFail();

        $this->assertSame('Rôle non défini', $user->role_name);
        $this->assertSame('Rôle non défini', $user->toArray()['role_name']);
    }

    public function test_company_settings_use_company_schema_field_names(): void
    {
        $this->actingAs($this->admin)
            ->putJson('/api/admin/company', [
                'name' => 'Africa Print Communication',
                'legal_form' => 'SARL',
                'ifu_number' => 'IFU-12345',
                'rccm_number' => 'RCCM-12345',
                'phone_primary' => '+225 01020304',
                'phone_secondary' => '+225 05060708',
                'email' => 'direction@example.com',
                'address' => 'Zone industrielle',
                'city' => 'Abidjan',
                'currency' => 'FCFA',
                'receipt_header' => 'Imprimerie et communication',
                'receipt_footer' => 'Merci.',
            ])
            ->assertOk()
            ->assertJsonPath('company.ifu_number', 'IFU-12345')
            ->assertJsonPath('company.rccm_number', 'RCCM-12345')
            ->assertJsonPath('company.phone_primary', '+225 01020304');

        $this->assertSame(
            'Zone industrielle',
            Company::current()->fresh()->address,
        );
    }

    public function test_admin_can_read_order_details_without_pos_permissions(): void
    {
        $fiscalYear = FiscalYear::active();
        $this->assertNotNull($fiscalYear);
        $order = Order::create([
            'fiscal_year_id' => $fiscalYear->id,
            'order_number' => 'ADMIN-READ-001',
            'user_id' => $this->secretary->id,
            'order_date' => now(),
            'status' => 'confirmed',
        ]);

        $this->actingAs($this->admin)
            ->getJson('/api/secretary/orders/'.$order->id)
            ->assertOk()
            ->assertJsonPath('order.id', $order->id);
    }

    public function test_admin_dashboard_reports_fiscal_year_financial_and_stock_metrics(): void
    {
        $fiscalYear = FiscalYear::active();
        $this->assertNotNull($fiscalYear);
        $order = Order::create([
            'fiscal_year_id' => $fiscalYear->id,
            'order_number' => 'DASHBOARD-001',
            'user_id' => $this->secretary->id,
            'order_date' => $fiscalYear->start_date->copy()->addDays(3),
            'status' => 'delivered',
            'total_amount' => 1200,
            'paid_amount' => 1000,
            'due_amount' => 200,
        ]);
        for ($index = 2; $index <= 26; $index++) {
            Order::create([
                'fiscal_year_id' => $fiscalYear->id,
                'order_number' => "DASHBOARD-$index",
                'user_id' => $this->secretary->id,
                'order_date' => $fiscalYear->start_date->copy()->addDays($index),
                'status' => 'delivered',
                'total_amount' => 0,
                'paid_amount' => 0,
                'due_amount' => 0,
            ]);
        }
        Payment::create([
            'fiscal_year_id' => $fiscalYear->id,
            'order_id' => $order->id,
            'user_id' => $this->secretary->id,
            'receipt_number' => 'DASH-PAY-001',
            'amount' => 1000,
            'payment_date' => now(),
        ]);
        Expense::create([
            'fiscal_year_id' => $fiscalYear->id,
            'user_id' => $this->accountant->id,
            'expense_number' => 'DASH-EXP-001',
            'category' => 'Test',
            'beneficiary' => 'Fournisseur test',
            'amount' => 300,
            'expense_date' => now()->toDateString(),
        ]);
        Product::create([
            'code' => 'DASH-STOCK-001',
            'name' => 'Vinyle suivi',
            'unit_price' => 125,
            'track_stock' => true,
            'stock_quantity' => 4,
        ]);

        $this->actingAs($this->admin)
            ->getJson('/api/admin/dashboard')
            ->assertOk()
            ->assertJsonPath('metrics.total_turnover', 1200)
            ->assertJsonPath('metrics.total_collected', 1000)
            ->assertJsonPath('metrics.total_due', 200)
            ->assertJsonPath('metrics.total_expenses', 300)
            ->assertJsonPath('metrics.cash_result', 700)
            ->assertJsonPath('stock.stock_value', 500)
            ->assertJsonPath('stock.tracked_products', 1)
            ->assertJsonCount(25, 'recent_orders');
    }

    public function test_admin_can_update_fiscal_year_and_delete_only_empty_inactive_years(): void
    {
        $activeYear = FiscalYear::active();
        $this->assertNotNull($activeYear);

        $this->actingAs($this->admin)
            ->putJson('/api/admin/fiscal-years/'.$activeYear->id, [
                'name' => 'Exercice principal modifié',
                'code' => $activeYear->code,
                'start_date' => $activeYear->start_date->toDateString(),
                'end_date' => $activeYear->end_date->toDateString(),
                'notes' => 'Mise à jour de test',
            ])
            ->assertOk()
            ->assertJsonPath('fiscal_year.name', 'Exercice principal modifié');

        $this->actingAs($this->admin)
            ->deleteJson('/api/admin/fiscal-years/'.$activeYear->id)
            ->assertStatus(409);

        $this->actingAs($this->admin)
            ->postJson('/api/admin/fiscal-years', [
                'name' => 'Exercice futur',
                'code' => 'FUTUR-2027',
                'start_date' => '2027-01-01',
                'end_date' => '2027-12-31',
            ])
            ->assertCreated();

        $emptyYear = FiscalYear::where('code', 'FUTUR-2027')->firstOrFail();
        $this->actingAs($this->admin)
            ->deleteJson('/api/admin/fiscal-years/'.$emptyYear->id)
            ->assertOk();
    }

    public function test_admin_can_configure_and_filter_tracked_stock_products(): void
    {
        $category = ProductCategory::create([
            'code' => 'TEST-STOCK',
            'name' => 'Stock de test',
        ]);
        $product = Product::create([
            'category_id' => $category->id,
            'code' => 'PROD-STOCK',
            'name' => 'Produit suivi',
            'unit' => 'unité',
            'unit_price' => 125,
        ]);

        $this->actingAs($this->admin)
            ->putJson('/api/admin/catalog/products/'.$product->id, [
                'track_stock' => true,
                'stock_quantity' => 4,
            ])
            ->assertOk()
            ->assertJsonPath('product.track_stock', true)
            ->assertJsonPath('product.stock_quantity', '4.00');

        $this->actingAs($this->admin)
            ->getJson('/api/admin/catalog?track_stock=true&category_id='.$category->id.'&per_page=6')
            ->assertOk()
            ->assertJsonCount(1, 'products.data')
            ->assertJsonPath('products.data.0.id', $product->id);
    }

    public function test_admin_cannot_access_cash_register_but_keeps_admin_access(): void
    {
        $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->assertStatus(200);
        $this->actingAs($this->admin)->getJson('/api/secretary/session/status')->assertForbidden();
        $this->actingAs($this->admin)->postJson('/api/secretary/session/start')->assertForbidden();
        $this->actingAs($this->admin)->postJson('/api/secretary/orders', [])->assertForbidden();
        $this->actingAs($this->admin)->getJson('/api/secretary/orders')->assertOk();
        $this->actingAs($this->admin)->getJson('/api/secretary/dashboard')->assertStatus(200);
        $this->actingAs($this->admin)->getJson('/api/accounting/dashboard')->assertStatus(200);
    }

    public function test_custom_role_permissions_are_enforced_and_never_grant_pos_access(): void
    {
        $role = Role::create([
            'slug' => 'catalog-reader',
            'name' => 'Lecteur catalogue',
            'permissions' => [
                'catalog' => ['view' => true, 'manage' => false],
            ],
            'is_system' => false,
        ]);
        $user = User::create([
            'name' => 'Lecteur',
            'email' => 'reader@example.com',
            'password' => Hash::make('reader-pass'),
            'role' => $role->slug,
            'is_active' => true,
        ]);

        $this->actingAs($user)
            ->getJson('/api/admin/catalog')
            ->assertOk();
        $this->actingAs($user)
            ->postJson('/api/admin/catalog/categories', [])
            ->assertForbidden();
        $this->actingAs($user)
            ->getJson('/api/admin/users')
            ->assertForbidden();
        $this->actingAs($user)
            ->getJson('/api/secretary/session/status')
            ->assertForbidden();
    }

    public function test_admin_can_create_custom_roles_and_cannot_delete_assigned_roles(): void
    {
        $response = $this->actingAs($this->admin)
            ->postJson('/api/admin/roles', [
                'name' => 'Gestionnaire de stock',
                'permissions' => [
                    'stock' => ['view' => true, 'manage' => true],
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('role.slug', 'gestionnaire-de-stock');

        $role = Role::where('slug', $response->json('role.slug'))->firstOrFail();
        $user = User::create([
            'name' => 'Gestionnaire',
            'email' => 'stock@example.com',
            'password' => Hash::make('stock-pass'),
            'role' => $role->slug,
            'is_active' => true,
        ]);

        $product = Product::create([
            'code' => 'ROLE-STOCK-001',
            'name' => 'Produit protégé',
            'unit_price' => 999,
            'track_stock' => false,
            'stock_quantity' => 0,
        ]);
        $this->actingAs($user)
            ->getJson('/api/admin/stock')
            ->assertOk();
        $this->actingAs($user)
            ->putJson('/api/admin/stock/products/'.$product->id, [
                'track_stock' => true,
                'stock_quantity' => 4,
                'unit_price' => 1,
            ])
            ->assertOk();
        $this->assertSame('999.00', $product->fresh()->unit_price);

        $this->actingAs($this->admin)
            ->deleteJson('/api/admin/roles/'.$role->slug)
            ->assertStatus(409);
    }
}
