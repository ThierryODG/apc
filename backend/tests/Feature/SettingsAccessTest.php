<?php

namespace Tests\Feature;

use App\Models\Company;
use App\Models\User;
use Database\Seeders\CompanySeeder;
use Database\Seeders\UserSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class SettingsAccessTest extends TestCase
{
    use RefreshDatabase;

    protected User $admin;

    protected User $secretary;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(CompanySeeder::class);
        $this->seed(UserSeeder::class);
        $this->admin = User::where('role', 'admin')->firstOrFail();
        $this->secretary = User::where('role', 'secretary')->firstOrFail();
    }

    public function test_admin_can_configure_a_hashed_settings_password(): void
    {
        $this->actingAs($this->admin)
            ->putJson('/api/admin/settings/access-password', [
                'password' => 'secure-passphrase',
            ])
            ->assertOk()
            ->assertJsonPath('configured', true);

        $hash = Company::current()->settings_access_password_hash;
        $this->assertNotSame('secure-passphrase', $hash);
        $this->assertTrue(Hash::check('secure-passphrase', $hash));

        $this->actingAs($this->admin)
            ->getJson('/api/admin/settings/access-password')
            ->assertOk()
            ->assertJsonPath('configured', true)
            ->assertJsonMissingPath('password');

        $this->actingAs($this->admin)
            ->getJson('/api/admin/company')
            ->assertOk()
            ->assertJsonMissingPath('company.settings_access_password_hash');
    }

    public function test_non_admin_can_unlock_with_the_configured_password_only(): void
    {
        Company::current()->forceFill([
            'settings_access_password_hash' => Hash::make('secure-passphrase'),
        ])->save();

        $this->actingAs($this->secretary)
            ->postJson('/api/settings/access-password/verify', [
                'password' => 'wrong-password',
            ])
            ->assertUnprocessable();

        $this->actingAs($this->secretary)
            ->postJson('/api/settings/access-password/verify', [
                'password' => 'secure-passphrase',
            ])
            ->assertOk()
            ->assertJsonPath('success', true);
    }

    public function test_only_admin_can_change_the_settings_password(): void
    {
        $this->actingAs($this->secretary)
            ->putJson('/api/admin/settings/access-password', [
                'password' => 'secure-passphrase',
            ])
            ->assertForbidden();
    }

    public function test_admin_can_disable_settings_password(): void
    {
        Company::current()->forceFill([
            'settings_access_password_hash' => Hash::make('secure-passphrase'),
        ])->save();

        $this->actingAs($this->admin)
            ->putJson('/api/admin/settings/access-password', [
                'password' => null,
            ])
            ->assertOk()
            ->assertJsonPath('configured', false);

        $this->assertNull(Company::current()->settings_access_password_hash);
    }

    public function test_database_cache_store_can_read_and_write(): void
    {
        $this->assertTrue(Schema::hasTable('cache'));
        $this->assertTrue(Schema::hasTable('cache_locks'));

        Cache::store('database')->put('settings-access-cache-test', 'ready', 60);

        $this->assertSame(
            'ready',
            Cache::store('database')->get('settings-access-cache-test'),
        );
    }
}
