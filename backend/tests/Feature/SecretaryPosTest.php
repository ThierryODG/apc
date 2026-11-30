<?php

namespace Tests\Feature;

use App\Models\CashFlow;
use App\Models\Company;
use App\Models\Customer;
use App\Models\FiscalYear;
use App\Models\Order;
use App\Models\Product;
use App\Models\User;
use App\Models\WorkSession;
use App\Services\Secretary\WorkSessionService;
use Database\Seeders\CompanySeeder;
use Database\Seeders\FiscalYearSeeder;
use Database\Seeders\ProductCatalogSeeder;
use Database\Seeders\UserSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class SecretaryPosTest extends TestCase
{
    use RefreshDatabase;

    protected User $secretary;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(CompanySeeder::class);
        $this->seed(FiscalYearSeeder::class);
        $this->seed(UserSeeder::class);
        $this->seed(ProductCatalogSeeder::class);

        $this->secretary = User::where('role', 'secretary')->first();
        $this->travelTo(now()->startOfDay()->setTime(9, 0));
        WorkSession::create([
            'user_id' => $this->secretary->id,
            'started_at' => now(),
            'last_activity_at' => now(),
        ]);
    }

    public function test_secretary_can_view_dashboard(): void
    {
        $response = $this->actingAs($this->secretary)->getJson('/api/secretary/dashboard');

        $response->assertStatus(200)
            ->assertJsonPath('success', true)
            ->assertJsonPath('scope', 'secretary')
            ->assertJsonStructure([
                'summary' => [
                    'today_sales_total',
                    'today_tickets_count',
                    'today_refunded_tickets_count',
                    'today_collected',
                    'orders_in_progress',
                ],
            ])
            ->assertJsonPath('payment_methods.cash', false);
    }

    public function test_dashboard_counts_refunded_tickets_once_per_order(): void
    {
        $yearId = FiscalYear::active()->id;
        foreach ([42, 42, 43] as $orderId) {
            CashFlow::create([
                'fiscal_year_id' => $yearId,
                'user_id' => $this->secretary->id,
                'flow_type' => 'out',
                'category' => 'vente_remboursement',
                'amount' => 100,
                'payment_method' => 'cash',
                'reference_type' => 'order',
                'reference_id' => $orderId,
                'description' => 'Remboursement de test',
                'flow_date' => now(),
            ]);
        }

        $this->actingAs($this->secretary)
            ->getJson('/api/secretary/dashboard')
            ->assertOk()
            ->assertJsonPath('summary.today_refunded_tickets_count', 2);
    }

    public function test_secretary_can_create_customer(): void
    {
        $response = $this->actingAs($this->secretary)->postJson('/api/secretary/customers', [
            'name' => 'M. Konan Jean',
            'phone' => '+225 07 44 55 66 77',
            'email' => 'konan@gmail.com',
            'ifu_number' => '0101998877665',
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('success', true)
            ->assertJsonPath('customer.name', 'M. Konan Jean');

        $this->assertDatabaseHas('customers', ['name' => 'M. Konan Jean']);
        $this->assertDatabaseHas('customers', [
            'name' => 'M. Konan Jean',
            'created_by_user_id' => $this->secretary->id,
        ]);
    }

    public function test_secretary_can_list_restore_and_permanently_delete_inactive_customers(): void
    {
        $customer = Customer::create([
            'code' => 'CLT-INACTIVE-1',
            'name' => 'Client désactivé',
            'is_active' => false,
        ]);

        $this->actingAs($this->secretary)
            ->getJson('/api/secretary/customers')
            ->assertOk()
            ->assertJsonMissing(['id' => $customer->id]);

        $this->actingAs($this->secretary)
            ->getJson('/api/secretary/customers?inactive=1')
            ->assertOk()
            ->assertJsonFragment(['id' => $customer->id]);

        $this->actingAs($this->secretary)
            ->patchJson("/api/secretary/customers/{$customer->id}/restore")
            ->assertOk()
            ->assertJsonPath('customer.is_active', true);

        $this->assertDatabaseHas('customers', [
            'id' => $customer->id,
            'is_active' => true,
        ]);

        $this->actingAs($this->secretary)
            ->deleteJson("/api/secretary/customers/{$customer->id}/permanent")
            ->assertStatus(409);

        $this->actingAs($this->secretary)
            ->deleteJson("/api/secretary/customers/{$customer->id}")
            ->assertOk();

        $this->actingAs($this->secretary)
            ->deleteJson("/api/secretary/customers/{$customer->id}/permanent")
            ->assertOk();

        $this->assertDatabaseMissing('customers', ['id' => $customer->id]);
    }

    public function test_surface_catalog_products_are_configured_for_dimensions(): void
    {
        foreach (['BACHE-EXT-M2', 'VINYLE-AUTO'] as $code) {
            $this->assertDatabaseHas('products', [
                'code' => $code,
                'allow_dimensions' => true,
                'length_field' => true,
                'width_field' => true,
            ]);
        }
    }

    public function test_order_preview_calculates_surface_quantity_from_product_dimensions(): void
    {
        $product = Product::where('code', 'BACHE-EXT-M2')->firstOrFail();

        $this->actingAs($this->secretary)
            ->postJson('/api/secretary/orders/preview', [
                'items' => [[
                    'product_id' => $product->id,
                    'designation' => $product->name,
                    'unit' => $product->unit,
                    'quantity' => 1,
                    'length' => 2.5,
                    'width' => 4,
                    'unit_price' => $product->unit_price,
                    'tax_rate' => 0,
                ]],
            ])
            ->assertOk()
            ->assertJsonPath('totals.items.0.quantity', 10)
            ->assertJsonPath('totals.items.0.surface_area', 10)
            ->assertJsonPath('totals.subtotal', 65000);
    }

    public function test_work_session_can_be_closed_manually_at_any_time(): void
    {
        $this->actingAs($this->secretary)
            ->postJson('/api/secretary/session/close')
            ->assertOk()
            ->assertJsonPath('session.closure_type', 'manual')
            ->assertJsonPath('session.ended_at', now()->toISOString());
    }

    public function test_work_session_is_closed_automatically_24_hours_after_opening(): void
    {
        $startedAt = now();
        $this->travelTo($startedAt->copy()->addHours(23)->addMinutes(59));
        WorkSession::query()->where('user_id', $this->secretary->id)->update([
            'last_activity_at' => now(),
        ]);
        $this->assertSame(0, app(WorkSessionService::class)->closeAutomaticallyExpired());

        $this->travelTo($startedAt->copy()->addHours(24));
        $this->assertSame(1, app(WorkSessionService::class)->closeAutomaticallyExpired());

        $this->assertDatabaseHas('work_sessions', [
            'user_id' => $this->secretary->id,
            'closure_type' => 'automatic',
            'ended_at' => $startedAt->copy()->addHours(24)->toDateTimeString(),
        ]);
    }

    public function test_session_status_closes_an_expired_session_automatically(): void
    {
        $startedAt = now();
        $this->travelTo($startedAt->copy()->addHours(24));

        $this->actingAs($this->secretary)
            ->getJson('/api/secretary/session/status')
            ->assertOk()
            ->assertJsonPath('current_session', null);

        $this->assertDatabaseHas('work_sessions', [
            'user_id' => $this->secretary->id,
            'closure_type' => 'automatic',
            'ended_at' => $startedAt->copy()->addHours(24)->toDateTimeString(),
        ]);
    }

    public function test_session_status_paginates_history_by_three_sessions(): void
    {
        foreach (range(1, 5) as $daysAgo) {
            $startedAt = now()->subDays($daysAgo);
            WorkSession::create([
                'user_id' => $this->secretary->id,
                'started_at' => $startedAt,
                'last_activity_at' => $startedAt,
                'ended_at' => $startedAt->copy()->addHours(2),
                'closure_type' => 'manual',
            ]);
        }

        $this->actingAs($this->secretary)
            ->getJson('/api/secretary/session/status?history_page=1')
            ->assertOk()
            ->assertJsonPath('history.current_page', 1)
            ->assertJsonPath('history.last_page', 2)
            ->assertJsonCount(3, 'history.data');

        $this->actingAs($this->secretary)
            ->getJson('/api/secretary/session/status?history_page=2')
            ->assertOk()
            ->assertJsonPath('history.current_page', 2)
            ->assertJsonCount(2, 'history.data');
    }

    public function test_active_session_orders_are_available_for_cash_report(): void
    {
        $session = WorkSession::query()
            ->where('user_id', $this->secretary->id)
            ->firstOrFail();

        $this->actingAs($this->secretary)
            ->getJson("/api/secretary/session/{$session->id}/orders")
            ->assertOk()
            ->assertJsonPath('session.id', $session->id);
    }

    public function test_secretary_can_hold_and_resume_a_sale_with_server_calculated_discount(): void
    {
        $product = Product::first();
        $response = $this->actingAs($this->secretary)->postJson('/api/secretary/orders/hold', [
            'discount_amount' => 1000,
            'items' => [
                [
                    'product_id' => $product->id,
                    'designation' => $product->name,
                    'quantity' => 2,
                    'unit_price' => 5000,
                    'tax_rate' => 0,
                    'discount_amount' => 500,
                ],
            ],
        ]);

        $response->assertCreated()
            ->assertJsonPath('order.status', 'draft')
            ->assertJsonPath('order.total_amount', '8500.00')
            ->assertJsonPath('order.discount_amount', '1500.00')
            ->assertJsonPath('order.order_discount_amount', '1000.00');

        $orderId = $response->json('order.id');
        $this->actingAs($this->secretary)
            ->postJson("/api/secretary/orders/{$orderId}/resume")
            ->assertOk()
            ->assertJsonPath('order.status', 'draft');

        $this->actingAs($this->secretary)
            ->putJson("/api/secretary/orders/{$orderId}/draft", [
                'discount_amount' => 1000,
                'items' => [
                    [
                        'product_id' => $product->id,
                        'designation' => $product->name,
                        'quantity' => 2,
                        'unit_price' => 5000,
                        'tax_rate' => 0,
                        'discount_amount' => 500,
                    ],
                ],
            ])
            ->assertOk()
            ->assertJsonPath('order.total_amount', '8500.00')
            ->assertJsonPath('order.order_discount_amount', '1000.00');

        $this->actingAs($this->secretary)
            ->postJson("/api/secretary/orders/{$orderId}/payments", [
                'payment_method' => 'mobile_money',
                'amount' => 8500,
                'amount_received' => 8500,
            ])
            ->assertOk()
            ->assertJsonPath('order.status', 'confirmed');
    }

    public function test_secretary_can_create_quote_from_catalog_product(): void
    {
        $product = Product::first();
        $customer = Customer::create([
            'code' => 'CLT-QUOTE-01',
            'name' => 'Client devis',
        ]);

        $response = $this->actingAs($this->secretary)->postJson('/api/secretary/inquiries', [
            'customer_id' => $customer->id,
            'product_id' => $product->id,
        ]);

        $response->assertCreated()
            ->assertJsonPath('inquiry.title', $product->name)
            ->assertJsonPath('inquiry.estimated_amount', $product->unit_price)
            ->assertJsonPath('inquiry.user_id', $this->secretary->id);
    }

    public function test_order_preview_returns_backend_totals_without_creating_an_order(): void
    {
        $product = Product::first();
        $response = $this->actingAs($this->secretary)->postJson('/api/secretary/orders/preview', [
            'discount_amount' => 1000,
            'items' => [
                [
                    'product_id' => $product->id,
                    'designation' => $product->name,
                    'quantity' => 2,
                    'unit_price' => 5000,
                    'tax_rate' => 0,
                ],
            ],
            'payment' => [
                'method' => 'mobile_money',
                'amount' => 9000,
                'amount_received' => 10000,
            ],
        ]);

        $response->assertOk()
            ->assertJsonPath('totals.total_amount', 9000)
            ->assertJsonPath('totals.change_returned', 1000)
            ->assertJsonPath('totals.items.0.designation', $product->name);
        $this->assertSame(0, Order::count());
    }

    public function test_secretary_can_create_pos_order_and_get_receipt(): void
    {
        Company::current()->update([
            'payment_methods' => array_merge(
                Company::defaultPaymentMethods(),
                ['cash' => true],
            ),
        ]);
        $product = Product::first();
        $customer = Customer::create([
            'code' => 'CLT-TEST-01',
            'name' => 'Client Test Guichet',
            'phone' => '+225 01 02 03 04 05',
        ]);

        // Création commande / ticket avec règlement espèces style Aronium
        $response = $this->actingAs($this->secretary)->postJson('/api/secretary/orders', [
            'customer_id' => $customer->id,
            'items' => [
                [
                    'product_id' => $product->id,
                    'designation' => $product->name,
                    'unit' => $product->unit,
                    'quantity' => 2,
                    'unit_price' => 5000,
                    'tax_rate' => 0,
                    'discount_amount' => 500, // Total attendu : (2*5000) - 500 = 9500
                ],
            ],
            'payment' => [
                'method' => 'cash',
                'amount' => 9500,
                'amount_received' => 10000, // Le client a donné 10 000 FCFA
            ],
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('success', true)
            ->assertJsonPath('order.total_amount', '9500.00')
            ->assertJsonPath('order.paid_amount', '9500.00')
            ->assertJsonPath('order.payment_status', 'paid');

        $orderId = $response->json('order.id');

        // Test de l'endpoint de génération de ticket / reçu
        $receiptResponse = $this->actingAs($this->secretary)->getJson("/api/secretary/orders/{$orderId}/receipt");

        $receiptResponse->assertStatus(200)
            ->assertJsonPath('success', true)
            ->assertJsonPath('receipt.header.company_name', 'Africa Print Communication')
            ->assertJsonPath('receipt.header.ifu_number', '0202011234567')
            ->assertJsonPath('receipt.totals.total_amount', 9500)
            ->assertJsonPath('receipt.payments.0.amount_received', 10000)
            ->assertJsonPath('receipt.payments.0.change_returned', 500) // Rendu 500 FCFA
            ->assertJsonStructure([
                'receipt' => [
                    'header' => ['company_name', 'ifu_number', 'phones'],
                    'ticket' => ['order_number', 'date', 'cashier'],
                    'customer' => ['name'],
                    'items',
                    'totals' => ['total_amount', 'paid_amount', 'currency'],
                    'payments',
                    'footer' => ['message'],
                ],
            ]);
    }

    public function test_closed_session_history_returns_only_its_sales_including_legacy_orders(): void
    {
        $product = Product::first();
        $item = [
            'product_id' => $product->id,
            'designation' => $product->name,
            'quantity' => 1,
            'unit_price' => 5000,
            'tax_rate' => 0,
        ];
        $firstSession = WorkSession::where('user_id', $this->secretary->id)->firstOrFail();
        $firstOrder = $this->actingAs($this->secretary)
            ->postJson('/api/secretary/orders', ['items' => [$item]])
            ->assertCreated()
            ->json('order');

        DB::table('orders')->where('id', $firstOrder['id'])->update([
            'work_session_id' => null,
        ]);
        $firstSession->update(['ended_at' => now()]);
        $secondSession = app(WorkSessionService::class)->start($this->secretary);

        $secondOrder = $this->actingAs($this->secretary)
            ->postJson('/api/secretary/orders', ['items' => [$item]])
            ->assertCreated()
            ->json('order');

        $response = $this->actingAs($this->secretary)
            ->getJson("/api/secretary/session/{$firstSession->id}/orders");

        $response->assertOk()
            ->assertJsonCount(1, 'orders.data')
            ->assertJsonPath('orders.data.0.id', $firstOrder['id'])
            ->assertJsonPath('orders.data.0.work_session_id', null);
        $this->assertNotSame($firstSession->id, $secondSession->id);
        $this->assertDatabaseHas('orders', [
            'id' => $secondOrder['id'],
            'work_session_id' => $secondSession->id,
        ]);
    }

    public function test_editing_and_cancelling_paid_sales_record_refunds_after_session_closes(): void
    {
        Company::current()->update([
            'payment_methods' => array_merge(
                Company::defaultPaymentMethods(),
                ['cash' => true],
            ),
        ]);
        $product = Product::first();
        $order = $this->actingAs($this->secretary)
            ->postJson('/api/secretary/orders', [
                'items' => [[
                    'product_id' => $product->id,
                    'designation' => $product->name,
                    'quantity' => 1,
                    'unit_price' => 10000,
                    'tax_rate' => 0,
                ]],
            ])
            ->assertCreated()
            ->json('order');

        $this->actingAs($this->secretary)
            ->postJson("/api/secretary/orders/{$order['id']}/payments", [
                'payment_method' => 'cash',
                'amount' => 5000,
            ])
            ->assertOk();
        $this->actingAs($this->secretary)
            ->postJson("/api/secretary/orders/{$order['id']}/payments", [
                'payment_method' => 'mobile_money',
                'amount' => 5000,
            ])
            ->assertOk();

        WorkSession::where('user_id', $this->secretary->id)
            ->whereNull('ended_at')
            ->update(['ended_at' => now()]);

        $this->actingAs($this->secretary)
            ->putJson("/api/secretary/orders/{$order['id']}", [
                'items' => [[
                    'product_id' => $product->id,
                    'designation' => $product->name,
                    'quantity' => 1,
                    'unit_price' => 3000,
                    'tax_rate' => 0,
                ]],
            ])
            ->assertOk()
            ->assertJsonPath('order.total_amount', '3000.00')
            ->assertJsonPath('order.paid_amount', '3000.00')
            ->assertJsonPath('order.refunded_amount', '7000.00')
            ->assertJsonPath('order.due_amount', '0.00');

        $this->assertDatabaseHas('cash_flows', [
            'reference_type' => 'order',
            'reference_id' => $order['id'],
            'flow_type' => 'out',
            'category' => 'vente_remboursement',
            'amount' => 5000,
            'payment_method' => 'mobile_money',
        ]);
        $this->assertDatabaseHas('cash_flows', [
            'reference_type' => 'order',
            'reference_id' => $order['id'],
            'flow_type' => 'out',
            'category' => 'vente_remboursement',
            'amount' => 2000,
            'payment_method' => 'cash',
        ]);

        $this->actingAs($this->secretary)
            ->postJson("/api/secretary/orders/{$order['id']}/cancel")
            ->assertOk()
            ->assertJsonPath('order.status', 'cancelled')
            ->assertJsonPath('order.payment_status', 'cancelled')
            ->assertJsonPath('order.paid_amount', '0.00')
            ->assertJsonPath('order.due_amount', '0.00')
            ->assertJsonPath('order.refunded_amount', '10000.00');

        $this->assertSame(3, DB::table('cash_flows')
            ->where('reference_type', 'order')
            ->where('reference_id', $order['id'])
            ->where('category', 'vente_remboursement')
            ->count());
        $this->assertSame(5000, (int) DB::table('cash_flows')
            ->where('reference_type', 'order')
            ->where('reference_id', $order['id'])
            ->where('category', 'vente_remboursement')
            ->where('payment_method', 'cash')
            ->sum('amount'));
        $this->assertSame(5000, (int) DB::table('cash_flows')
            ->where('reference_type', 'order')
            ->where('reference_id', $order['id'])
            ->where('category', 'vente_remboursement')
            ->where('payment_method', 'mobile_money')
            ->sum('amount'));

        app(WorkSessionService::class)->start($this->secretary);
        $this->actingAs($this->secretary)
            ->getJson('/api/secretary/dashboard')
            ->assertOk()
            ->assertJsonPath('summary.today_sales_total', 0)
            ->assertJsonPath('summary.today_tickets_count', 0)
            ->assertJsonPath('summary.today_collected', 0)
            ->assertJsonPath('summary.orders_in_progress', 0)
            ->assertJsonPath('summary.unpaid_orders_count', 0);

        $this->actingAs($this->secretary)
            ->getJson("/api/secretary/orders/{$order['id']}/receipt")
            ->assertOk()
            ->assertJsonPath('receipt.ticket.status', 'cancelled')
            ->assertJsonPath('receipt.totals.total_amount', 3000)
            ->assertJsonPath('receipt.totals.refunded_amount', 10000);
    }

    public function test_cash_payments_are_disabled_by_default_and_admin_can_enable_them(): void
    {
        $product = Product::first();
        $item = [
            'product_id' => $product->id,
            'designation' => $product->name,
            'quantity' => 1,
            'unit_price' => 5000,
            'tax_rate' => 0,
        ];

        $this->actingAs($this->secretary)
            ->postJson('/api/secretary/orders', [
                'items' => [$item],
                'payment' => [
                    'method' => 'cash',
                    'amount' => 5000,
                ],
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('payment.method');

        $draft = $this->actingAs($this->secretary)
            ->postJson('/api/secretary/orders/hold', ['items' => [$item]])
            ->assertCreated();

        $this->actingAs($this->secretary)
            ->postJson("/api/secretary/orders/{$draft->json('order.id')}/payments", [
                'payment_method' => 'cash',
                'amount' => 5000,
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('payment_method');

        $methods = Company::defaultPaymentMethods();
        $methods['cash'] = true;
        $admin = User::where('role', 'admin')->first();

        $this->actingAs($admin)
            ->putJson('/api/admin/payment-methods', [
                'payment_methods' => array_fill_keys(array_keys($methods), false),
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('payment_methods');

        $this->actingAs($admin)
            ->putJson('/api/admin/payment-methods', ['payment_methods' => $methods])
            ->assertOk()
            ->assertJsonPath('payment_methods.cash', true);

        $this->actingAs($this->secretary)
            ->postJson('/api/secretary/orders', [
                'items' => [$item],
                'payment' => [
                    'method' => 'cash',
                    'amount' => 5000,
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('order.payment_status', 'paid');
    }

    public function test_admin_can_manage_catalog_with_dimensions(): void
    {
        $admin = User::where('role', 'admin')->first();

        $createCategory = $this->actingAs($admin)->postJson('/api/admin/catalog/categories', [
            'code' => 'CAT-SIGN',
            'name' => 'Signalétique / Vinyle',
            'description' => 'Bâches, affiches, vinyles',
            'is_active' => true,
        ]);

        $createCategory->assertStatus(201)
            ->assertJsonPath('success', true);

        $categoryId = $createCategory->json('category.id');

        $createProduct = $this->actingAs($admin)->postJson('/api/admin/catalog/products', [
            'category_id' => $categoryId,
            'code' => 'VINYLE-STD',
            'name' => 'Vinyle adhésif standard',
            'description' => 'Impression sur vinyle adhésif',
            'unit' => 'm²',
            'unit_price' => 7500,
            'tax_rate' => 0,
            'allow_dimensions' => true,
            'length_field' => true,
            'width_field' => true,
            'length_label' => 'Longueur (m)',
            'width_label' => 'Largeur (m)',
            'default_length' => 1,
            'default_width' => 1,
        ]);

        $createProduct->assertStatus(201)
            ->assertJsonPath('success', true)
            ->assertJsonPath('product.allow_dimensions', true)
            ->assertJsonPath('product.length_field', true)
            ->assertJsonPath('product.width_field', true);

        $productId = $createProduct->json('product.id');

        $getCatalog = $this->actingAs($admin)->getJson('/api/admin/catalog');
        $getCatalog->assertStatus(200)
            ->assertJsonPath('success', true)
            ->assertJsonFragment([
                'code' => 'VINYLE-STD',
                'allow_dimensions' => true,
                'length_field' => true,
                'width_field' => true,
            ]);

        $update = $this->actingAs($admin)->putJson("/api/admin/catalog/products/{$productId}", [
            'name' => 'Vinyle adhésif premium',
            'unit_price' => 9000,
            'allow_dimensions' => true,
            'length_field' => true,
            'width_field' => true,
            'default_length' => 2,
            'default_width' => 1.5,
        ]);

        $update->assertStatus(200)
            ->assertJsonPath('success', true)
            ->assertJsonPath('product.name', 'Vinyle adhésif premium')
            ->assertJsonPath('product.default_length', '2.00')
            ->assertJsonPath('product.default_width', '1.50');

        $delete = $this->actingAs($admin)->deleteJson("/api/admin/catalog/products/{$productId}");
        $delete->assertStatus(200)
            ->assertJsonPath('success', true);
    }
}
